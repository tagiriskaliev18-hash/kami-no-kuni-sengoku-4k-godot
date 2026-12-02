"""
Stage 2: Blender 5.3 AAA 4K Remaster of the 7 Star Heroes & Demons.

Processes each star character directly from its reference .glb in game/public/assets/models/
with bespoke high-poly sculpted additions, Catmull-Clark Subdivision + 3D material-aware
sculpt displacement, Spring_* secondary physics bone chains, unified non-overlapping UVMap,
4096x4096 Cycles OptiX GPU texture baking (albedo, normal, orm, comic_mask, emission),
and 4-tier LODs (_LOD0.._LOD3) exported to godot_remaster/assets/raw_glb/{heroes,demons}/.

Usage:
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_heroes_demons.py
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_heroes_demons.py -- --only unit_hero_shiro
"""

from __future__ import annotations

import math
import sys
import time
from pathlib import Path

import bpy
from mathutils import Vector

# Ensure local imports work when launched via Blender --python
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import (
    OUT_GLB_ROOT,
    SRC_MODELS_DIR,
    SculptAdder,
    add_helper_bone,
    apply_subsurf_and_sculpt,
    bake_4k_textures,
    build_aaa_export_material,
    build_unified_uv_atlas,
    convert_tris_to_quads,
    enhance_materials_for_baking,
    export_aaa_glb,
    finalize_meshes_and_generate_lods,
    find_bone_ci,
    get_bone_head_tail,
    import_reference_glb,
    inject_spring_chains,
    preserve_source_uvs_and_wire_materials,
    setup_cycles_optix,
)


def _find_mesh(meshes: list[bpy.types.Object], name: str) -> bpy.types.Object:
    for m in meshes:
        if m.name == name:
            return m
    for m in meshes:
        if name.lower() in m.name.lower():
            return m
    return meshes[0]


# ===========================================================================
# 1. UNIT_HERO_SHIRO (Kansai Dragon + Rider Shiro, 80k-110k tris LOD0)
# ===========================================================================
def remaster_unit_hero_shiro() -> None:
    asset_name = "unit_hero_shiro"
    out_glb = OUT_GLB_ROOT / "heroes" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    dragon_body = _find_mesh(meshes, "Kansai_Dragon_Body")
    dragon_wings = _find_mesh(meshes, "Kansai_Dragon_Wings")
    rider_regalia = _find_mesh(meshes, "Shiro_Rider_Regalia")

    # --- A. Bespoke Sculpted High-Poly Additions on Kansai_Dragon_Body ---
    sc = SculptAdder(dragon_body)

    # 1) Articulated dorsal ridge spines along entire neck -> back -> tail
    spine_chain = ["Neck3", "Neck2", "Neck1", "Chest", "DragonRoot", "Pelvis", "Tail1", "Tail2", "Tail3", "Tail4"]
    for bi, bname in enumerate(spine_chain):
        h, t = get_bone_head_tail(arm, bname)
        mid = (h + t) * 0.5
        tang = (t - h).normalized()
        up = Vector((0.0, 0.0, 1.0))
        if abs(tang.dot(up)) > 0.9:
            up = Vector((0.0, 1.0, 0.0))
        dorsal = (up - tang * up.dot(tang)).normalized()
        if dorsal.z < 0.0:
            dorsal = -dorsal
        # 2 sculpted spines per vertebra (main + secondary swept-back ridge spine)
        for sub_i, frac in enumerate((0.25, 0.72)):
            base = h.lerp(t, frac) + dorsal * (0.42 if bi < 6 else 0.24)
            scale_h = (0.72 if bi < 5 else 0.55 - 0.05 * (bi - 5)) * (1.0 if sub_i == 0 else 0.76)
            sweep = Vector((0.0, 0.38, 0.12)) if bi < 3 else Vector((0.0, 0.55, 0.20))
            pts = [
                base,
                base + dorsal * (scale_h * 0.45) + sweep * 0.30,
                base + dorsal * (scale_h * 0.85) + sweep * 0.75,
                base + dorsal * (scale_h * 1.10) + sweep * 1.15,
            ]
            rads = [0.13 * scale_h, 0.095 * scale_h, 0.055 * scale_h, 0.012 * scale_h]
            mat_n = "Mat_KansaiCrimsonSpine" if sub_i == 0 else "Mat_KansaiObsidian"
            sc.add_tube(pts, rads, mat_n, [{bname: 1.0}] * 4, sides=8, flatten=0.55, ridge_amp=0.12, ridge_freq=4.0)

    # 2) Layered dragon scale crest crown & branching gilded antlers on Head
    h_head, t_head = get_bone_head_tail(arm, "Head")
    for side in (-1.0, 1.0):
        # Sweeping gilded dragon antler with forked tine
        a0 = h_head + Vector((side * 0.34, -0.18, 0.55))
        a1 = a0 + Vector((side * 0.48, 0.65, 0.72))
        a2 = a1 + Vector((side * 0.52, 0.85, 0.68))
        a3 = a2 + Vector((side * 0.26, 0.55, 0.55))
        sc.add_tube(
            [a0, a1, a2, a3],
            [0.14, 0.105, 0.068, 0.018],
            "Mat_KansaiGold",
            [{"Head": 1.0}] * 4,
            sides=10,
            ridge_amp=0.14,
            ridge_freq=6.0,
            twist=2.4 * side,
        )
        # Antler tine fork
        f1 = a1 + Vector((side * 0.38, 0.12, 0.58))
        f2 = f1 + Vector((side * 0.22, 0.20, 0.48))
        sc.add_tube([a1, f1, f2], [0.08, 0.05, 0.012], "Mat_KansaiGold", [{"Head": 1.0}] * 3, sides=8)

        # Cheek scale crest fins
        for ci in range(3):
            c0 = h_head + Vector((side * (0.48 + ci * 0.05), -0.45 + ci * 0.28, 0.12 + ci * 0.14))
            c1 = c0 + Vector((side * 0.35, 0.42, 0.16))
            c2 = c1 + Vector((side * 0.28, 0.38, 0.08))
            sc.add_tube([c0, c1, c2], [0.09, 0.055, 0.014], "Mat_KansaiCrimsonSpine", [{"Head": 1.0}] * 3, sides=6, flatten=0.45)

    # 3) Forked glowing ember tongue & interlocking ivory fangs inside Head & Jaw
    h_jaw, t_jaw = get_bone_head_tail(arm, "Jaw")
    tongue_pts = [
        h_jaw + Vector((0.0, -0.15, 0.14)),
        h_jaw + Vector((0.0, -0.72, 0.10)),
        h_jaw + Vector((0.0, -1.22, 0.02)),
    ]
    sc.add_tube(tongue_pts, [0.16, 0.11, 0.055], "Mat_KansaiThroat", [{"Jaw": 1.0}] * 3, sides=8, flatten=0.35)
    for side in (-1.0, 1.0):
        fork = [
            tongue_pts[-1],
            tongue_pts[-1] + Vector((side * 0.10, -0.34, -0.05)),
            tongue_pts[-1] + Vector((side * 0.18, -0.62, -0.09)),
        ]
        sc.add_tube(fork, [0.045, 0.028, 0.008], "Mat_KansaiThroat", [{"Jaw": 1.0}] * 3, sides=6, flatten=0.4)
        # Upper fangs (Head) & lower fangs (Jaw)
        for fi in range(4):
            fy = -0.58 - fi * 0.24
            fx = side * (0.31 - fi * 0.035)
            f_len = 0.28 if fi == 1 else 0.19
            # Upper fang
            u0 = Vector((fx, h_head.y + fy - 0.55, h_head.z - 0.14))
            u1 = u0 + Vector((side * 0.02, -0.05, -f_len * 0.55))
            u2 = u0 + Vector((side * 0.01, -0.02, -f_len))
            sc.add_tube([u0, u1, u2], [0.048, 0.030, 0.006], "Mat_KansaiIvory", [{"Head": 1.0}] * 3, sides=6)
            # Lower fang
            l0 = Vector((fx * 0.90, h_jaw.y + fy - 0.28, h_jaw.z + 0.04))
            l1 = l0 + Vector((side * 0.02, -0.04, f_len * 0.50))
            l2 = l0 + Vector((side * 0.01, -0.01, f_len * 0.88))
            sc.add_tube([l0, l1, l2], [0.042, 0.026, 0.006], "Mat_KansaiIvory", [{"Jaw": 1.0}] * 3, sides=6)

    # 4) Flowing sculpted whiskers + flaming dorsal tail plume ribbons (driven by Spring bones!)
    for side, wbone in ((1.0, "WhiskerL"), (-1.0, "WhiskerR")):
        wh, wt = get_bone_head_tail(arm, wbone)
        wpts = [
            wh,
            wh + Vector((side * 0.95, -0.15, 0.15)),
            wh + Vector((side * 1.95, 0.45, 0.42)),
            wh + Vector((side * 2.75, 1.15, 0.18)),
            wh + Vector((side * 3.35, 1.75, -0.15)),
        ]
        sc.add_tube(wpts, [0.075, 0.058, 0.042, 0.026, 0.010], "Mat_KansaiGold", [{wbone: 1.0}] * 5, sides=8, twist=3.5 * side)

    t4_h, t4_t = get_bone_head_tail(arm, "Tail4")
    t_dir = (t4_t - t4_h).normalized()
    for p_off, w_scale in ((0.0, 1.0), (0.28, 0.72), (-0.28, 0.72)):
        c_pts = [
            t4_t + Vector((p_off * 0.4, 0.0, 0.0)),
            t4_t + t_dir * 0.9 + Vector((p_off * 0.8, 0.2, 0.35)),
            t4_t + t_dir * 1.9 + Vector((p_off * 1.1, 0.4, 0.55)),
            t4_t + t_dir * 2.9 + Vector((p_off * 1.3, 0.6, 0.30)),
        ]
        sc.add_ribbon(
            c_pts,
            [0.34 * w_scale, 0.46 * w_scale, 0.30 * w_scale, 0.06 * w_scale],
            0.055,
            [Vector((1.0, 0.0, 0.0))] * 4,
            "Mat_KansaiCrimsonSpine",
            [{"Tail4": 1.0}] * 4,
            width_segs=4,
            wave_amp=0.05,
        )

    sc.commit()

    # --- B. Bespoke Sculpted Wing Bone Struts, Talons & Membrane Veins on Kansai_Dragon_Wings ---
    scw = SculptAdder(dragon_wings)
    for side, pref in ((1.0, "WingL"), (-1.0, "WingR")):
        b_up = find_bone_ci(arm, [f"{pref}_Up", f"{pref}_Upper"])
        b_mid = find_bone_ci(arm, [f"{pref}_Mid", f"{pref}_Outer"])
        b_tip = find_bone_ci(arm, [f"{pref}_Tip", f"{pref}_Outer"])
        if not b_up or not b_tip:
            continue
        wu_h, wu_t = get_bone_head_tail(arm, b_up)
        wm_h, wm_t = get_bone_head_tail(arm, b_mid or b_tip)
        wt_h, wt_t = get_bone_head_tail(arm, b_tip)
        if b_mid == b_tip:
            # 2-bone wing (Upper -> Outer): derive mid-joint cleanly along Upper -> Outer
            joint_mid = wu_t.copy()
            wrist = wm_h.lerp(wt_t, 0.35)
        else:
            joint_mid = wm_h.copy()
            wrist = wt_h.copy()
        # Articulated leading-edge arm & wrist bone strut
        arm_pts = [wu_h, wu_h.lerp(joint_mid, 0.5) + Vector((0, -0.12, 0.10)), joint_mid, wrist, wt_t]
        arm_ws = [{b_up: 1.0}, {b_up: 0.65, b_mid: 0.35}, {b_mid: 1.0}, {b_tip: 1.0}, {b_tip: 1.0}]
        scw.add_tube(arm_pts, [0.22, 0.17, 0.14, 0.10, 0.035], "Mat_KansaiObsidian", arm_ws, sides=8, ridge_amp=0.10, ridge_freq=4.0)

        # Curved ivory wing-thumb claw at wing wrist joint
        claw_pts = [
            wrist,
            wrist + Vector((side * 0.25, -0.65, 0.45)),
            wrist + Vector((side * 0.38, -1.05, 0.22)),
        ]
        scw.add_tube(claw_pts, [0.11, 0.065, 0.015], "Mat_KansaiIvory", [{b_tip: 1.0}] * 3, sides=8)

        # 4 radiating finger-bone spars + raised organic vascular veins across wing membrane
        for fi in range(4):
            spar_end = wrist.lerp(wt_t, 0.18 + fi * 0.20) + Vector((side * (0.4 - fi * 0.45), 1.65 + fi * 0.28, -1.65 - fi * 0.38))
            spar_mid = wrist.lerp(spar_end, 0.52) + Vector((0.0, 0.15, 0.18))
            w_spar = {b_up: 0.35, b_tip: 0.65} if fi < 2 else {b_tip: 1.0}
            scw.add_tube([wrist, spar_mid, spar_end], [0.085, 0.052, 0.016], "Mat_KansaiObsidian", [w_spar] * 3, sides=6)
            # Branching glowing crimson membrane vein off each spar
            v_branch = spar_mid + Vector((-side * 0.42, 0.65, -0.58))
            scw.add_tube([spar_mid, spar_mid.lerp(v_branch, 0.5), v_branch], [0.036, 0.024, 0.010], "Mat_KansaiCrimsonSpine", [w_spar] * 3, sides=5)

    scw.commit()

    # --- C. Bespoke Samurai Regalia Sculpt on Shiro_Rider_Regalia ---
    scr = SculptAdder(rider_regalia)
    r_head, _ = get_bone_head_tail(arm, "head")
    # Ornate twin gilded kuwagata kabuto horns + maedate sun crest
    for side in (-1.0, 1.0):
        kpts = [
            r_head + Vector((side * 0.08, -0.22, 0.36)),
            r_head + Vector((side * 0.34, -0.26, 0.62)),
            r_head + Vector((side * 0.52, -0.18, 0.96)),
            r_head + Vector((side * 0.38, -0.10, 1.18)),
        ]
        scr.add_tube(kpts, [0.055, 0.068, 0.045, 0.010], "Mat_KansaiGold", [{"head": 1.0}] * 4, sides=6, flatten=0.32)

    # Layered o-yoroi sode shoulder plates on left & right arms
    for side, abone in ((1.0, "arm_L"), (-1.0, "arm_R")):
        ah, at = get_bone_head_tail(arm, abone)
        for pi in range(3):
            p_ctr = ah.lerp(at, 0.15 + pi * 0.25) + Vector((side * 0.18, 0.04, 0.06 - pi * 0.10))
            scr.add_armor_plate(
                center=p_ctr,
                normal=Vector((side * 0.88, 0.15, 0.42)),
                tangent=Vector((0.0, 1.0, 0.0)),
                width=0.38 - pi * 0.03,
                height=0.14,
                thickness=0.028,
                curve=0.06,
                mat_name="Mat_ShiroLacquer" if pi % 2 == 0 else "Mat_KansaiGold",
                weights={abone: 1.0},
            )

    # Twin billowing crimson cloak edge streamers for Spring_Cloak_L / Spring_Cloak_R!
    cl1_h, _ = get_bone_head_tail(arm, "Cloak1")
    cl2_h, cl2_t = get_bone_head_tail(arm, "Cloak2")
    for side in (1.0, -1.0):
        pts = [
            cl1_h + Vector((side * 0.44, 0.06, -0.05)),
            cl2_h + Vector((side * 0.62, 0.18, -0.08)),
            cl2_t + Vector((side * 0.78, 0.42, -0.15)),
            cl2_t + Vector((side * 0.92, 0.92, -0.58)),
        ]
        ws = [{"Cloak1": 0.9, "Cloak2": 0.1}, {"Cloak1": 0.3, "Cloak2": 0.7}, {"Cloak2": 1.0}, {"Cloak2": 1.0}]
        scr.add_ribbon(
            pts,
            [0.32, 0.42, 0.48, 0.34],
            0.036,
            [Vector((1.0, 0.0, 0.0))] * 4,
            "Mat_ShiroCrimson",
            ws,
            width_segs=4,
            wave_amp=0.04,
        )
    scr.commit()

    # --- D. Unified UVMap -> AAA Subdivision + Sculpt Displacement (80k-110k tris!) ---
    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(
        meshes,
        target_min_tris=82000,
        target_max_tris=108000,
        disp_strength=0.0042,
        subsurf_levels_override={"Kansai_Dragon_Body": 1, "Kansai_Dragon_Wings": 2, "Shiro_Rider_Body": 1, "Shiro_Rider_Regalia": 1},
    )

    # --- E. Secondary Physics Spring Bone Chains ---
    wl_h, _ = get_bone_head_tail(arm, "WhiskerL")
    wr_h, _ = get_bone_head_tail(arm, "WhiskerR")
    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Cloak_L",
                "parent": "Cloak1",
                "points": [
                    cl1_h + Vector((0.44, 0.06, -0.05)),
                    cl2_h + Vector((0.62, 0.18, -0.08)),
                    cl2_t + Vector((0.78, 0.42, -0.15)),
                    cl2_t + Vector((0.92, 0.92, -0.58)),
                ],
                "radius": 0.85,
                "blend": 0.78,
                "target_meshes": ["Shiro_Rider_Regalia"],
                "mat_keywords": ["crimson", "lacquer"],
            },
            {
                "prefix": "Spring_Cloak_R",
                "parent": "Cloak1",
                "points": [
                    cl1_h + Vector((-0.44, 0.06, -0.05)),
                    cl2_h + Vector((-0.62, 0.18, -0.08)),
                    cl2_t + Vector((-0.78, 0.42, -0.15)),
                    cl2_t + Vector((-0.92, 0.92, -0.58)),
                ],
                "radius": 0.85,
                "blend": 0.78,
                "target_meshes": ["Shiro_Rider_Regalia"],
                "mat_keywords": ["crimson", "lacquer"],
            },
            {
                "prefix": "Spring_Whisker_L",
                "parent": "WhiskerL",
                "points": [
                    wl_h + Vector((0.95, -0.15, 0.15)),
                    wl_h + Vector((1.95, 0.45, 0.42)),
                    wl_h + Vector((2.75, 1.15, 0.18)),
                    wl_h + Vector((3.35, 1.75, -0.15)),
                ],
                "radius": 0.75,
                "blend": 0.85,
                "target_meshes": ["Kansai_Dragon_Body"],
                "mat_keywords": ["gold", "crimson"],
            },
            {
                "prefix": "Spring_Whisker_R",
                "parent": "WhiskerR",
                "points": [
                    wr_h + Vector((-0.95, -0.15, 0.15)),
                    wr_h + Vector((-1.95, 0.45, 0.42)),
                    wr_h + Vector((-2.75, 1.15, 0.18)),
                    wr_h + Vector((-3.35, 1.75, -0.15)),
                ],
                "radius": 0.75,
                "blend": 0.85,
                "target_meshes": ["Kansai_Dragon_Body"],
                "mat_keywords": ["gold", "crimson"],
            },
            {
                "prefix": "Spring_Tail",
                "parent": "Tail4",
                "points": [
                    t4_t,
                    t4_t + t_dir * 0.95 + Vector((0.0, 0.2, 0.35)),
                    t4_t + t_dir * 1.95 + Vector((0.0, 0.4, 0.55)),
                    t4_t + t_dir * 2.95 + Vector((0.0, 0.6, 0.30)),
                ],
                "radius": 1.15,
                "blend": 0.82,
                "target_meshes": ["Kansai_Dragon_Body"],
            },
        ],
    )

    # --- F. 4K Cycles OptiX Baking + 4-Tier LODs + GLB Export ---
    mat_meta = enhance_materials_for_baking(meshes, asset_scale=0.45)
    tex_dir = bake_4k_textures(asset_name, meshes, mat_meta, resolution=4096, ao_samples=24)
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# 2. DEMON_AKURYO (Shadow Fiend Obsidian Ribcage + Soul Core, 50k-70k tris)
# ===========================================================================
def remaster_demon_akuryo() -> None:
    asset_name = "demon_akuryo"
    out_glb = OUT_GLB_ROOT / "demons" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    mesh = _find_mesh(meshes, "Demon_Akuryo_Mesh")
    sc = SculptAdder(mesh)

    ch_h, ch_t = get_bone_head_tail(arm, "Chest")
    sm_h, _ = get_bone_head_tail(arm, "Spine_Mid")
    so_h, _ = get_bone_head_tail(arm, "SoulOrbit")
    t1_h, t1_t = get_bone_head_tail(arm, "Tail_1")
    t2_h, t2_t = get_bone_head_tail(arm, "Tail_2")
    t3_h, t3_t = get_bone_head_tail(arm, "Tail_3")

    # 1) Shattered jagged obsidian ribcage arches framing hollow hellfire chest
    for ri in range(5):
        z_r = 1.24 + ri * 0.115
        span_x = 0.28 + 0.12 * math.sin(ri / 4.0 * math.pi)
        for side in (-1.0, 1.0):
            pts = [
                Vector((side * 0.08, 0.16, z_r + 0.03)),
                Vector((side * (span_x * 0.82), 0.06, z_r + 0.01)),
                Vector((side * span_x, -0.12, z_r - 0.03)),
                Vector((side * (span_x * 0.48), -0.27, z_r - 0.06)),
                Vector((side * (span_x * 0.22), -0.31, z_r - 0.04)),
            ]
            rads = [0.036, 0.042, 0.036, 0.024, 0.008]
            wb = "Chest" if ri >= 2 else "Spine_Mid"
            sc.add_tube(pts, rads, "SF_VolcanicHorn", [{wb: 1.0}] * 5, sides=8, flatten=0.65, ridge_amp=0.18, ridge_freq=4.0)

    # 2) Pulsing faceted hellfire soul core suspended inside ribcage + glowing vortex ring
    core_ctr = Vector((0.0, -0.09, 1.50))
    sc.add_faceted_orb(core_ctr, 0.145, "SF_HellfireCore", {"Chest": 1.0}, segs=18, rings=12, fluting=0.14)
    sc.add_torus_ring(core_ctr, Vector((0.2, 0.9, 0.3)), 0.22, 0.022, "SF_SoulShard", {"Chest": 1.0}, major_segs=28, minor_segs=8, wave_amp=0.018, wave_freq=6)

    # 3) 7 Orbiting sculpted crystal soul-shards & ember ribbons on SoulOrbit
    orbit_ctr = Vector((0.0, 0.34, 1.78))
    for si in range(7):
        ang = -math.pi * 0.35 + (math.pi * 1.70) * (si / 6.0)
        p_c = orbit_ctr + Vector((math.cos(ang) * 0.68, math.sin(ang) * 0.26, math.sin(ang * 2.0) * 0.22))
        sc.add_tube(
            [p_c + Vector((0, 0, -0.14)), p_c, p_c + Vector((0, 0, 0.18))],
            [0.010, 0.052, 0.008],
            "SF_SoulShard" if si % 2 == 0 else "SF_HellfireCore",
            [{"SoulOrbit": 1.0}] * 3,
            sides=6,
        )

    # 4) Swirling helical smoke vortex tendrils & tattered shadow rags along Tail_1..3 & Spring tails!
    tail_defs = [
        ("C", Vector((0.0, 0.18, 0.95)), Vector((0.0, 0.42, 0.55)), Vector((0.0, 0.62, 0.22)), Vector((0.0, 0.88, 0.03))),
        ("L", Vector((0.26, 0.14, 0.96)), Vector((0.46, 0.34, 0.58)), Vector((0.62, 0.52, 0.26)), Vector((0.76, 0.78, 0.06))),
        ("R", Vector((-0.26, 0.14, 0.96)), Vector((-0.46, 0.34, 0.58)), Vector((-0.62, 0.52, 0.26)), Vector((-0.76, 0.78, 0.06))),
    ]
    for tag, p0, p1, p2, p3 in tail_defs:
        # Swirling smoke ribbon
        sc.add_ribbon(
            [p0, p1, p2, p3],
            [0.24, 0.28, 0.20, 0.05],
            0.032,
            [Vector((1.0, 0.0, 0.0))] * 4,
            "SF_SmokeTendril",
            [{"Tail_1": 1.0}, {"Tail_2": 1.0}, {"Tail_3": 1.0}, {"Tail_3": 1.0}],
            width_segs=4,
            wave_amp=0.035,
        )
        # Helical ember tendril wrapped around smoke tail
        h_pts = []
        h_ws = []
        for k in range(9):
            tf = k / 8.0
            base_p = p0.lerp(p3, tf)
            ang = tf * math.pi * 4.0 + (0.0 if tag == "C" else 1.5)
            r_h = 0.12 * (1.0 - tf * 0.65)
            h_pts.append(base_p + Vector((math.cos(ang) * r_h, math.sin(ang) * r_h, 0.0)))
            h_ws.append({"Tail_1": 1.0} if tf < 0.35 else ({"Tail_2": 1.0} if tf < 0.70 else {"Tail_3": 1.0}))
        sc.add_tube(h_pts, [0.032 * (1.0 - 0.75 * (k / 8.0)) for k in range(9)], "SF_ObsidianSkin", h_ws, sides=6)

    # 5) Jagged volcanic shoulder horn spikes & elongated razor hand claws
    for side, sbone, hbone in ((1.0, "Shoulder_L", "Hand_L"), (-1.0, "Shoulder_R", "Hand_R")):
        sh, _ = get_bone_head_tail(arm, sbone)
        for ki in range(3):
            b0 = sh + Vector((side * (0.05 + ki * 0.08), 0.04 + ki * 0.04, 0.14 - ki * 0.03))
            b1 = b0 + Vector((side * 0.18, 0.12, 0.22 - ki * 0.04))
            b2 = b1 + Vector((side * 0.16, 0.18, 0.18))
            sc.add_tube([b0, b1, b2], [0.052, 0.032, 0.008], "SF_VolcanicHorn", [{sbone: 1.0}] * 3, sides=6)
        hh, ht = get_bone_head_tail(arm, hbone)
        hdir = (ht - hh).normalized()
        for ci in range(3):
            c0 = ht + Vector((side * (ci - 1) * 0.055, 0.0, 0.02))
            c1 = c0 + hdir * 0.16 + Vector((0.0, -0.05, -0.04))
            c2 = c1 + hdir * 0.14 + Vector((0.0, -0.06, -0.06))
            sc.add_tube([c0, c1, c2], [0.026, 0.016, 0.004], "SF_RazorClaw", [{hbone: 1.0}] * 3, sides=6)

    sc.commit()

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(meshes, target_min_tris=52000, target_max_tris=68000, disp_strength=0.0052)

    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Tail_C",
                "parent": "Tail_1",
                "points": [Vector((0.0, 0.18, 0.95)), Vector((0.0, 0.42, 0.55)), Vector((0.0, 0.62, 0.22)), Vector((0.0, 0.88, 0.03))],
                "radius": 0.42,
                "blend": 0.82,
            },
            {
                "prefix": "Spring_Tail_L",
                "parent": "Tail_1",
                "points": [Vector((0.26, 0.14, 0.96)), Vector((0.46, 0.34, 0.58)), Vector((0.62, 0.52, 0.26)), Vector((0.76, 0.78, 0.06))],
                "radius": 0.40,
                "blend": 0.82,
            },
            {
                "prefix": "Spring_Tail_R",
                "parent": "Tail_1",
                "points": [Vector((-0.26, 0.14, 0.96)), Vector((-0.46, 0.34, 0.58)), Vector((-0.62, 0.52, 0.26)), Vector((-0.76, 0.78, 0.06))],
                "radius": 0.40,
                "blend": 0.82,
            },
        ],
    )

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=1.0)
    tex_dir = bake_4k_textures(asset_name, meshes, mat_meta, resolution=4096, ao_samples=24)
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# 3. UNIT_HERO_ONIJUTSU (Lava Obsidian Oni Warlord, 55k-80k tris LOD0)
# ===========================================================================
def remaster_unit_hero_onijutsu() -> None:
    asset_name = "unit_hero_onijutsu"
    out_glb = OUT_GLB_ROOT / "heroes" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    # CRITICAL GAMEPLAY CONTRACT: Ensure exact 'Head' bone exists alongside animated 'head', 'ForearmL', 'Jaw'!
    add_helper_bone(arm, "Head", "head")

    regalia = _find_mesh(meshes, "Hero_Onijutsu_Regalia")
    sc = SculptAdder(regalia)

    hd_h, _ = get_bone_head_tail(arm, "head")
    jaw_h, _ = get_bone_head_tail(arm, "Jaw")
    cp1_h, _ = get_bone_head_tail(arm, "cape1")
    cp2_h, _ = get_bone_head_tail(arm, "cape2")
    cp3_h, cp3_t = get_bone_head_tail(arm, "cape3")

    # 1) Burning obsidian o-yoroi shoulder spikes & armored lamellar pauldrons
    for side, sbone in ((1.0, "shoulder_L"), (-1.0, "shoulder_R")):
        sh, _ = get_bone_head_tail(arm, sbone)
        for pi in range(3):
            p_ctr = sh + Vector((side * (0.28 + pi * 0.06), 0.0, 0.24 - pi * 0.16))
            sc.add_armor_plate(
                p_ctr,
                Vector((side * 0.85, 0.12, 0.48)),
                Vector((0.0, 1.0, 0.0)),
                width=0.58 - pi * 0.05,
                height=0.22,
                thickness=0.045,
                curve=0.09,
                mat_name="Mat_OniObsidianMagma" if pi != 1 else "Mat_OniCrimsonLacquer",
                weights={sbone: 1.0},
            )
            # Volcanic shoulder spikes erupting from armor
            sp0 = p_ctr + Vector((side * 0.10, -0.05 + pi * 0.08, 0.10))
            sp1 = sp0 + Vector((side * 0.28, 0.08, 0.32))
            sp2 = sp1 + Vector((side * 0.22, 0.14, 0.34))
            sc.add_tube([sp0, sp1, sp2], [0.085, 0.052, 0.012], "Mat_OniClawHorn", [{sbone: 1.0}] * 3, sides=6)

    # 2) Sculpted fiery flame-ring halo behind shoulders with 12 licking magma flame tongues
    halo_ctr = Vector((0.0, 0.28, 4.02))
    sc.add_torus_ring(halo_ctr, Vector((0.0, 1.0, 0.0)), 1.16, 0.065, "Mat_OniFireRingHalo", {"chest": 1.0}, major_segs=36, minor_segs=8, wave_amp=0.045, wave_freq=12)
    for fi in range(12):
        ang = 2.0 * math.pi * fi / 12.0
        rad_v = Vector((math.cos(ang), 0.0, math.sin(ang)))
        tang_v = Vector((-math.sin(ang), 0.0, math.cos(ang)))
        f0 = halo_ctr + rad_v * 1.15
        f1 = f0 + rad_v * 0.24 + tang_v * 0.10 + Vector((0.0, 0.04, 0.08))
        f2 = f1 + rad_v * 0.26 - tang_v * 0.06 + Vector((0.0, 0.08, 0.14))
        sc.add_tube([f0, f1, f2], [0.085, 0.055, 0.010], "Mat_OniMoltenEdge", [{"chest": 1.0}] * 3, sides=6, flatten=0.45)

    # 3) Wild sculpted sumi-ink oni mane locks flowing along Spring_Hair_01..03!
    for li in range(9):
        frac = (li / 8.0) * 2.0 - 1.0  # -1..1
        m0 = hd_h + Vector((frac * 0.42, 0.26, 0.38 - abs(frac) * 0.18))
        m1 = m0 + Vector((frac * 0.22, 0.42, -0.32))
        m2 = m1 + Vector((frac * 0.18, 0.44, -0.58))
        m3 = m2 + Vector((frac * 0.12, 0.36, -0.55))
        sc.add_ribbon(
            [m0, m1, m2, m3],
            [0.24, 0.28, 0.20, 0.05],
            0.055,
            [Vector((1.0, 0.0, 0.0))] * 4,
            "Mat_OniSumiMane",
            [{"head": 1.0}] * 4,
            width_segs=4,
            wave_amp=0.045,
        )

    # 4) Sculpted tattered war cloak panels along cape1..3 & Spring_Cloak_01..03
    for side in (-0.42, 0.0, 0.42):
        pts = [
            cp1_h + Vector((side, 0.06, 0.0)),
            cp2_h + Vector((side * 1.18, 0.14, 0.0)),
            cp3_h + Vector((side * 1.32, 0.20, 0.0)),
            cp3_t + Vector((side * 1.45, 0.36, -0.32)),
        ]
        ws = [{"cape1": 1.0}, {"cape2": 1.0}, {"cape3": 1.0}, {"cape3": 1.0}]
        sc.add_ribbon(pts, [0.36, 0.42, 0.46, 0.30], 0.042, [Vector((1.0, 0.0, 0.0))] * 4, "Mat_OniCrimsonLacquer", ws, width_segs=4, wave_amp=0.04)

    # 5) Fierce protruding oni tusks on Jaw + molten flame crest along right odachi blade
    for side in (-1.0, 1.0):
        t0 = jaw_h + Vector((side * 0.17, -0.22, -0.02))
        t1 = t0 + Vector((side * 0.06, -0.10, 0.14))
        t2 = t1 + Vector((side * 0.03, -0.04, 0.16))
        sc.add_tube([t0, t1, t2], [0.052, 0.034, 0.008], "Mat_OniIvoryTusk", [{"Jaw": 1.0}] * 3, sides=6)

    # Molten odachi flame tendrils along existing Mat_OniBladeFlame axis
    b_start = Vector((-0.65, -0.60, 2.35))
    b_end = Vector((1.18, -2.25, 3.22))
    for k in range(6):
        tf = k / 5.0
        bp = b_start.lerp(b_end, tf)
        f_pts = [bp, bp + Vector((0.08, -0.10, 0.22)), bp + Vector((0.18, -0.18, 0.42))]
        sc.add_tube(f_pts, [0.055, 0.036, 0.008], "Mat_OniBladeFlame", [{"hand_R": 1.0}] * 3, sides=6, flatten=0.4)

    sc.commit()

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(meshes, target_min_tris=58000, target_max_tris=78000, disp_strength=0.0046)

    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Hair",
                "parent": "head",
                "points": [
                    hd_h + Vector((0.0, 0.28, 0.35)),
                    hd_h + Vector((0.0, 0.68, 0.02)),
                    hd_h + Vector((0.0, 1.08, -0.52)),
                    hd_h + Vector((0.0, 1.42, -1.08)),
                ],
                "radius": 0.95,
                "blend": 0.80,
                "target_meshes": ["Hero_Onijutsu_Regalia"],
                "mat_keywords": ["mane", "sumi"],
            },
            {
                "prefix": "Spring_Cloak",
                "parent": "cape1",
                "points": [
                    cp1_h + Vector((0.0, 0.08, 0.0)),
                    cp2_h + Vector((0.0, 0.14, 0.0)),
                    cp3_h + Vector((0.0, 0.20, 0.0)),
                    cp3_t + Vector((0.0, 0.36, -0.32)),
                ],
                "radius": 1.05,
                "blend": 0.78,
                "target_meshes": ["Hero_Onijutsu_Regalia"],
                "mat_keywords": ["lacquer", "obsidian"],
            },
        ],
    )

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=0.517)
    tex_dir = bake_4k_textures(asset_name, meshes, mat_meta, resolution=4096, ao_samples=24)
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# 4. UNIT_HERO_DZUMAMOTO (Solar Mandala Monk, 50k-75k tris LOD0)
# ===========================================================================
def remaster_unit_hero_dzumamoto() -> None:
    asset_name = "unit_hero_dzumamoto"
    out_glb = OUT_GLB_ROOT / "heroes" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    regalia = _find_mesh(meshes, "Dzumamoto_Regalia")
    sc = SculptAdder(regalia)

    sh_h, _ = get_bone_head_tail(arm, "SolarHalo")
    or_h, _ = get_bone_head_tail(arm, "OrbRing")
    hl_h, hl_t = get_bone_head_tail(arm, "Hagoromo_L")
    hr_h, hr_t = get_bone_head_tail(arm, "Hagoromo_R")
    fl_h, fl_t = get_bone_head_tail(arm, "forearm_L")
    fr_h, fr_t = get_bone_head_tail(arm, "forearm_R")

    # 1) Sculpted ornate openwork golden lotus mandala on SolarHalo
    halo_c = Vector((0.0, sh_h.y, sh_h.z))
    sc.add_torus_ring(halo_c, Vector((0.0, 1.0, 0.0)), 1.02, 0.048, "Mat_Dzumamoto_MandalaGold", {"SolarHalo": 1.0}, major_segs=48, minor_segs=8, wave_amp=0.025, wave_freq=16)
    sc.add_torus_ring(halo_c, Vector((0.0, 1.0, 0.0)), 0.72, 0.032, "Mat_Dzumamoto_Gold", {"SolarHalo": 1.0}, major_segs=40, minor_segs=8)
    sc.add_torus_ring(halo_c, Vector((0.0, 1.0, 0.0)), 0.36, 0.024, "Mat_Dzumamoto_Gold", {"SolarHalo": 1.0}, major_segs=28, minor_segs=8)
    for si in range(16):
        ang = 2.0 * math.pi * si / 16.0
        rdir = Vector((math.cos(ang), 0.0, math.sin(ang)))
        # Filigree mandala spoke
        sc.add_tube(
            [halo_c + rdir * 0.36, halo_c + rdir * 0.72, halo_c + rdir * 1.02],
            [0.022, 0.028, 0.018],
            "Mat_Dzumamoto_Gold",
            [{"SolarHalo": 1.0}] * 3,
            sides=6,
        )
        # Outer sculpted golden lotus/sun flame petal
        p0 = halo_c + rdir * 1.02
        p1 = halo_c + rdir * 1.18 + Vector((0.0, 0.02, 0.0))
        p2 = halo_c + rdir * 1.32
        sc.add_tube([p0, p1, p2], [0.052, 0.038, 0.008], "Mat_Dzumamoto_MandalaGold", [{"SolarHalo": 1.0}] * 3, sides=6, flatten=0.38)

    # 2) 9 Engraved high-poly fluted solar spheres with tilted golden rune rings on OrbRing!
    orb_ctr = Vector((0.0, -0.32, 3.28))
    for oi in range(9):
        ang = -math.pi * 0.12 + (math.pi * 1.24) * (oi / 8.0)
        ox = math.cos(ang) * 0.78
        oz = math.sin(ang) * 0.56
        oy = -0.36 + abs(math.cos(ang)) * 0.18
        oc = Vector((ox, oy, 3.16 + oz))
        sc.add_faceted_orb(oc, 0.095, "Mat_Dzumamoto_OrbCore", {"OrbRing": 1.0}, segs=16, rings=10, fluting=0.10)
        ring_ax = Vector((math.sin(ang) * 0.5, 0.8, math.cos(ang) * 0.5))
        sc.add_torus_ring(oc, ring_ax, 0.135, 0.014, "Mat_Dzumamoto_OrbFlare", {"OrbRing": 1.0}, major_segs=20, minor_segs=6)

    # 3) Thick billowing celestial silk ribbons (Hagoromo_L & Hagoromo_R) + golden tasseled tips
    for side, hbone, hh in ((1.0, "Hagoromo_L", hl_h), (-1.0, "Hagoromo_R", hr_h)):
        pts = [
            hh + Vector((side * 0.10, 0.04, 0.25)),
            hh + Vector((side * 0.52, 0.12, 0.58)),
            hh + Vector((side * 0.96, 0.24, 0.28)),
            hh + Vector((side * 1.18, 0.38, -0.45)),
            hh + Vector((side * 1.05, 0.54, -1.25)),
        ]
        sc.add_ribbon(
            pts,
            [0.24, 0.30, 0.34, 0.28, 0.14],
            0.032,
            [Vector((0.0, 1.0, 0.0))] * 5,
            "Mat_Dzumamoto_HagoromoSilk",
            [{hbone: 1.0}] * 5,
            width_segs=5,
            wave_amp=0.045,
        )
        # Golden silk tassel finial at ribbon end
        sc.add_faceted_orb(pts[-1], 0.065, "Mat_Dzumamoto_Gold", {hbone: 1.0}, segs=12, rings=8)

    # 4) Draped pleated indigo monk sleeves on forearm_L / forearm_R for Spring_Sleeve_L/R
    for side, fbone, fh, ft in ((1.0, "forearm_L", fl_h, fl_t), (-1.0, "forearm_R", fr_h, fr_t)):
        mid = fh.lerp(ft, 0.55)
        s_pts = [
            mid + Vector((side * 0.04, 0.0, -0.05)),
            mid + Vector((side * 0.08, 0.06, -0.42)),
            mid + Vector((side * 0.12, 0.12, -0.82)),
        ]
        sc.add_ribbon(
            s_pts,
            [0.36, 0.44, 0.38],
            0.036,
            [Vector((0.0, 1.0, 0.0))] * 3,
            "Mat_Dzumamoto_IndigoKesa",
            [{fbone: 1.0}] * 3,
            width_segs=4,
            wave_amp=0.038,
        )

    sc.commit()

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(meshes, target_min_tris=52000, target_max_tris=72000, disp_strength=0.0038)

    # Spring chains: Hagoromo_L/R (_01..03) and Sleeve_L/R (_01..02)
    fl_mid = fl_h.lerp(fl_t, 0.55)
    fr_mid = fr_h.lerp(fr_t, 0.55)
    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Hagoromo_L",
                "parent": "Hagoromo_L",
                "points": [
                    hl_h + Vector((0.52, 0.12, 0.58)),
                    hl_h + Vector((0.96, 0.24, 0.28)),
                    hl_h + Vector((1.18, 0.38, -0.45)),
                    hl_h + Vector((1.05, 0.54, -1.25)),
                ],
                "radius": 0.65,
                "blend": 0.85,
                "target_meshes": ["Dzumamoto_Regalia"],
                "mat_keywords": ["hagoromo", "silk", "gold"],
            },
            {
                "prefix": "Spring_Hagoromo_R",
                "parent": "Hagoromo_R",
                "points": [
                    hr_h + Vector((-0.52, 0.12, 0.58)),
                    hr_h + Vector((-0.96, 0.24, 0.28)),
                    hr_h + Vector((-1.18, 0.38, -0.45)),
                    hr_h + Vector((-1.05, 0.54, -1.25)),
                ],
                "radius": 0.65,
                "blend": 0.85,
                "target_meshes": ["Dzumamoto_Regalia"],
                "mat_keywords": ["hagoromo", "silk", "gold"],
            },
            {
                "prefix": "Spring_Sleeve_L",
                "parent": "forearm_L",
                "points": [
                    fl_mid + Vector((0.04, 0.0, -0.05)),
                    fl_mid + Vector((0.08, 0.06, -0.42)),
                    fl_mid + Vector((0.12, 0.12, -0.82)),
                ],
                "radius": 0.52,
                "blend": 0.82,
                "target_meshes": ["Dzumamoto_Regalia", "Dzumamoto_Body"],
                "mat_keywords": ["indigo", "kesa", "sohei"],
            },
            {
                "prefix": "Spring_Sleeve_R",
                "parent": "forearm_R",
                "points": [
                    fr_mid + Vector((-0.04, 0.0, -0.05)),
                    fr_mid + Vector((-0.08, 0.06, -0.42)),
                    fr_mid + Vector((-0.12, 0.12, -0.82)),
                ],
                "radius": 0.52,
                "blend": 0.82,
                "target_meshes": ["Dzumamoto_Regalia", "Dzumamoto_Body"],
                "mat_keywords": ["indigo", "kesa", "sohei"],
            },
        ],
    )

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=0.45)
    tex_dir = bake_4k_textures(asset_name, meshes, mat_meta, resolution=4096, ao_samples=24)
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# 5. DEMON_SUUIBA (Hunched Blood Predator, 48k-65k tris LOD0)
# ===========================================================================
def remaster_demon_suuiba() -> None:
    asset_name = "demon_suuiba"
    out_glb = OUT_GLB_ROOT / "demons" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    mesh = _find_mesh(meshes, "Demon_Suuiba_Mesh")
    sc = SculptAdder(mesh)

    pel_h, _ = get_bone_head_tail(arm, "Pelvis")
    sp_h, sp_t = get_bone_head_tail(arm, "Spine")
    ch_h, ch_t = get_bone_head_tail(arm, "Chest")
    hd_h, _ = get_bone_head_tail(arm, "Head")
    jaw_h, _ = get_bone_head_tail(arm, "Jaw")

    # 1) Exposed anatomical dorsal spine vertebrae spikes & taut bloody tendon cords along hunched back
    for vi in range(8):
        tf = vi / 7.0
        base = sp_h.lerp(ch_t, tf) + Vector((0.0, 0.24 - 0.14 * tf, 0.08))
        tip = base + Vector((0.0, 0.18 + 0.06 * math.sin(tf * math.pi), 0.14))
        wb = "Spine" if tf < 0.45 else "Chest"
        sc.add_tube([base, base.lerp(tip, 0.5), tip], [0.036, 0.024, 0.006], "Suuiba_ObsidianBone", [{wb: 1.0}] * 3, sides=6)

    # Exposed strained anatomical muscle/tendon cords over hunched shoulders & ribs
    for side in (-1.0, 1.0):
        for ti in range(4):
            t0 = sp_h + Vector((side * (0.10 + ti * 0.045), 0.14 - ti * 0.04, 0.06 + ti * 0.09))
            t1 = ch_h + Vector((side * (0.22 + ti * 0.03), -0.02 - ti * 0.05, 0.10 + ti * 0.06))
            t2 = ch_t + Vector((side * (0.16 + ti * 0.02), -0.14 - ti * 0.04, 0.08 + ti * 0.04))
            sc.add_tube([t0, t1, t2], [0.024, 0.032, 0.020], "Suuiba_Sinew", [{"Spine": 0.5, "Chest": 0.5}, {"Chest": 1.0}, {"Chest": 1.0}], sides=7)

    # 2) Interlocking predator fangs inside Head & Jaw
    for side in (-1.0, 1.0):
        for fi in range(4):
            fx = side * (0.09 - fi * 0.018)
            fy = -0.12 - fi * 0.04
            u0 = hd_h + Vector((fx, fy, -0.02))
            sc.add_tube([u0, u0 + Vector((0, -0.01, -0.05)), u0 + Vector((0, 0, -0.095))], [0.014, 0.009, 0.002], "Suuiba_Fang", [{"Head": 1.0}] * 3, sides=5)
            l0 = jaw_h + Vector((fx * 0.9, fy * 0.8, 0.01))
            sc.add_tube([l0, l0 + Vector((0, -0.01, 0.045)), l0 + Vector((0, 0, 0.085))], [0.013, 0.008, 0.002], "Suuiba_Fang", [{"Jaw": 1.0}] * 3, sides=5)

    # 3) Heavily serrated twin blood-steel arm blades with jagged sawtooth barbs on BladeL/BladeR
    for side, bbone in ((1.0, "BladeL"), (-1.0, "BladeR")):
        b_start = Vector((side * 0.49, -0.22, 1.15))
        b_end = Vector((side * 0.50, -0.88, 0.82))
        for si in range(7):
            tf = si / 6.0
            p0 = b_start.lerp(b_end, tf)
            # Jagged backwards-hooked sawtooth barb along blade spine
            p1 = p0 + Vector((side * 0.02, 0.04, 0.065))
            p2 = p0 + Vector((side * 0.03, 0.09, 0.095))
            sc.add_tube([p0, p1, p2], [0.024, 0.016, 0.004], "Suuiba_BloodSteel", [{bbone: 1.0}] * 3, sides=5, flatten=0.4)

    # 4) Bloody tattered war-cloth wrappings & hanging waist tassels along Spring_Tassel_L/R!
    for side in (1.0, -1.0):
        pts = [
            pel_h + Vector((side * 0.22, 0.04, -0.04)),
            pel_h + Vector((side * 0.30, 0.14, -0.34)),
            pel_h + Vector((side * 0.36, 0.24, -0.66)),
            pel_h + Vector((side * 0.38, 0.34, -0.92)),
        ]
        sc.add_ribbon(
            pts,
            [0.14, 0.18, 0.15, 0.05],
            0.018,
            [Vector((0.0, 1.0, 0.0))] * 4,
            "Suuiba_WarCloth",
            [{"Pelvis": 1.0}] * 4,
            width_segs=4,
            wave_amp=0.022,
        )
        # Secondary frayed strap
        pts2 = [p + Vector((-side * 0.04, 0.08, 0.02)) for p in pts]
        sc.add_ribbon(pts2, [0.09, 0.11, 0.08, 0.03], 0.014, [Vector((0.0, 1.0, 0.0))] * 4, "Suuiba_WarCloth", [{"Pelvis": 1.0}] * 4, width_segs=3, wave_amp=0.018)

    sc.commit()

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(meshes, target_min_tris=50000, target_max_tris=64000, disp_strength=0.0048)

    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Tassel_L",
                "parent": "Pelvis",
                "points": [
                    pel_h + Vector((0.22, 0.04, -0.04)),
                    pel_h + Vector((0.30, 0.14, -0.34)),
                    pel_h + Vector((0.36, 0.24, -0.66)),
                    pel_h + Vector((0.38, 0.34, -0.92)),
                ],
                "radius": 0.30,
                "blend": 0.85,
                "mat_keywords": ["cloth", "war"],
            },
            {
                "prefix": "Spring_Tassel_R",
                "parent": "Pelvis",
                "points": [
                    pel_h + Vector((-0.22, 0.04, -0.04)),
                    pel_h + Vector((-0.30, 0.14, -0.34)),
                    pel_h + Vector((-0.36, 0.24, -0.66)),
                    pel_h + Vector((-0.38, 0.34, -0.92)),
                ],
                "radius": 0.30,
                "blend": 0.85,
                "mat_keywords": ["cloth", "war"],
            },
        ],
    )

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=1.0)
    tex_dir = bake_4k_textures(asset_name, meshes, mat_meta, resolution=4096, ao_samples=24)
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# 6. DEMON_JOROGUMO (Silk Kimono Maiden / Spider Queen, 50k-70k tris LOD0)
# ===========================================================================
def remaster_demon_jorogumo() -> None:
    asset_name = "demon_jorogumo"
    out_glb = OUT_GLB_ROOT / "demons" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    body = _find_mesh(meshes, "Jorogumo_Body")
    skirt = _find_mesh(meshes, "Jorogumo_MaidenSkirt")
    spider = _find_mesh(meshes, "Jorogumo_SpiderParts")

    hd_h, hd_t = get_bone_head_tail(arm, "Head")
    fl_h, fl_t = get_bone_head_tail(arm, "ForearmL")
    fr_h, fr_t = get_bone_head_tail(arm, "ForearmR")

    # --- A. Jorogumo_Body: Ornate kanzashi hairpins, flowing raven tresses, draped furisode sleeves ---
    scb = SculptAdder(body)
    # Golden kanzashi hairpins with floral orbs piercing high bun
    for side in (-1.0, 1.0):
        p0 = hd_t + Vector((side * 0.04, 0.04, 0.16))
        p1 = p0 + Vector((side * 0.24, 0.08, 0.12))
        scb.add_tube([p0, p1], [0.012, 0.008], "Joro_Gold", [{"Head": 1.0}] * 2, sides=8)
        scb.add_faceted_orb(p1, 0.026, "Joro_Gold", {"Head": 1.0}, segs=12, rings=8)

    # Flowing raven court-lady hair locks down back along Spring_Hair_01..03
    for hi in range(5):
        frac = (hi / 4.0) * 2.0 - 1.0
        hpts = [
            hd_h + Vector((frac * 0.10, 0.12, 0.14)),
            hd_h + Vector((frac * 0.14, 0.18, -0.14)),
            hd_h + Vector((frac * 0.16, 0.22, -0.44)),
            hd_h + Vector((frac * 0.15, 0.26, -0.72)),
        ]
        scb.add_ribbon(hpts, [0.09, 0.11, 0.09, 0.03], 0.016, [Vector((1.0, 0.0, 0.0))] * 4, "Joro_Hair", [{"Head": 1.0}] * 4, width_segs=4, wave_amp=0.014)

    # Long draping furisode silk kimono sleeves hanging from ForearmL / ForearmR!
    for side, fbone, fh, ft in ((1.0, "ForearmL", fl_h, fl_t), (-1.0, "ForearmR", fr_h, fr_t)):
        mid = fh.lerp(ft, 0.5)
        spts = [
            mid + Vector((side * 0.02, 0.0, -0.02)),
            mid + Vector((side * 0.04, 0.05, -0.26)),
            mid + Vector((side * 0.06, 0.10, -0.52)),
        ]
        scb.add_ribbon(spts, [0.22, 0.28, 0.26], 0.016, [Vector((0.0, 1.0, 0.0))] * 3, "Joro_Kimono", [{fbone: 1.0}] * 3, width_segs=5, wave_amp=0.020)
    scb.commit()

    # --- B. Jorogumo_MaidenSkirt: Deeply pleated brocade silk skirt hems & obi sash tails ---
    scs = SculptAdder(skirt)
    for pi in range(10):
        ang = 2.0 * math.pi * pi / 10.0
        r_top = 0.22
        r_bot = 0.42
        pts = [
            Vector((math.cos(ang) * r_top, math.sin(ang) * r_top, 0.88)),
            Vector((math.cos(ang) * 0.30, math.sin(ang) * 0.30, 0.58)),
            Vector((math.cos(ang) * 0.37, math.sin(ang) * 0.37, 0.28)),
            Vector((math.cos(ang) * r_bot, math.sin(ang) * r_bot, 0.03)),
        ]
        sb = "SkirtFront" if math.sin(ang) < 0 else "SkirtBack"
        tdir = Vector((-math.sin(ang), math.cos(ang), 0.0))
        scs.add_ribbon(pts, [0.14, 0.19, 0.23, 0.25], 0.016, [tdir] * 4, "Joro_Kimono", [{sb: 1.0}] * 4, width_segs=4, wave_amp=0.018)
    scs.commit()

    # --- C. Jorogumo_SpiderParts: Razor chitin leg spurs + armored carapace + skull venom markings ---
    scsp = SculptAdder(spider)
    leg_prefixes = ["SpLeg_TopL", "SpLeg_TopR", "SpLeg_L1", "SpLeg_L2", "SpLeg_L3", "SpLeg_R1", "SpLeg_R2", "SpLeg_R3"]
    for lp in leg_prefixes:
        if lp not in arm.data.bones:
            continue
        side = 1.0 if "L" in lp.split("_")[1] else -1.0
        for seg_sfx in ("", "_Mid", "_Low"):
            bn = f"{lp}{seg_sfx}"
            if bn not in arm.data.bones:
                continue
            lh, lt = get_bone_head_tail(arm, bn)
            mid = lh.lerp(lt, 0.55)
            # Razor serrated chitin spur blade protruding from each leg joint
            spur_dir = Vector((side * 0.22, 0.08, 0.30 if seg_sfx != "_Low" else -0.10)).normalized()
            scsp.add_tube(
                [mid, mid + spur_dir * 0.10, mid + spur_dir * 0.20],
                [0.030, 0.018, 0.004],
                "Joro_Chitin",
                [{bn: 1.0}] * 3,
                sides=6,
                flatten=0.45,
            )

    # Armored chitin plates & glowing violet skull/hourglass venom emblems on Abdomen1 & Abdomen2!
    ab1_h, ab1_t = get_bone_head_tail(arm, "Abdomen1")
    ab2_h, ab2_t = get_bone_head_tail(arm, "Abdomen2")
    for ci in range(4):
        tf = ci / 3.0
        pc = ab1_h.lerp(ab2_t, 0.22 + tf * 0.65) + Vector((0.0, 0.0, 0.34 - abs(tf - 0.5) * 0.14))
        ab_b = "Abdomen1" if tf < 0.45 else "Abdomen2"
        scsp.add_armor_plate(pc, Vector((0.0, 0.15, 0.98)), Vector((1.0, 0.0, 0.0)), width=0.58 - abs(tf - 0.5) * 0.28, height=0.18, thickness=0.028, curve=0.14, mat_name="Joro_Chitin", weights={ab_b: 1.0})

    # Glowing violet skull-eye & venom sac crests on dorsal abdomen
    skull_c = ab2_h.lerp(ab2_t, 0.45) + Vector((0.0, 0.02, 0.38))
    scsp.add_faceted_orb(skull_c + Vector((0.12, -0.06, 0.01)), 0.055, "Joro_Violet", {"Abdomen2": 1.0}, segs=12, rings=8)
    scsp.add_faceted_orb(skull_c + Vector((-0.12, -0.06, 0.01)), 0.055, "Joro_Violet", {"Abdomen2": 1.0}, segs=12, rings=8)
    scsp.add_faceted_orb(skull_c + Vector((0.0, 0.12, -0.02)), 0.075, "Joro_Violet", {"Abdomen2": 1.0}, segs=14, rings=10, fluting=0.12)
    scsp.commit()

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(
        meshes,
        target_min_tris=52000,
        target_max_tris=68000,
        disp_strength=0.0040,
        subsurf_levels_override={"Jorogumo_Body": 1, "Jorogumo_MaidenSkirt": 2, "Jorogumo_SpiderParts": 1},
    )

    fl_mid = fl_h.lerp(fl_t, 0.5)
    fr_mid = fr_h.lerp(fr_t, 0.5)
    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Hair",
                "parent": "Head",
                "points": [
                    hd_h + Vector((0.0, 0.12, 0.14)),
                    hd_h + Vector((0.0, 0.18, -0.14)),
                    hd_h + Vector((0.0, 0.22, -0.44)),
                    hd_h + Vector((0.0, 0.26, -0.72)),
                ],
                "radius": 0.30,
                "blend": 0.84,
                "target_meshes": ["Jorogumo_Body"],
                "mat_keywords": ["hair"],
            },
            {
                "prefix": "Spring_Sleeve_L",
                "parent": "ForearmL",
                "points": [
                    fl_mid + Vector((0.02, 0.0, -0.02)),
                    fl_mid + Vector((0.04, 0.05, -0.26)),
                    fl_mid + Vector((0.06, 0.10, -0.52)),
                ],
                "radius": 0.32,
                "blend": 0.84,
                "target_meshes": ["Jorogumo_Body"],
                "mat_keywords": ["kimono", "obi"],
            },
            {
                "prefix": "Spring_Sleeve_R",
                "parent": "ForearmR",
                "points": [
                    fr_mid + Vector((-0.02, 0.0, -0.02)),
                    fr_mid + Vector((-0.04, 0.05, -0.26)),
                    fr_mid + Vector((-0.06, 0.10, -0.52)),
                ],
                "radius": 0.32,
                "blend": 0.84,
                "target_meshes": ["Jorogumo_Body"],
                "mat_keywords": ["kimono", "obi"],
            },
        ],
    )

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=1.0)
    # Bake MaidenSkirt and SpiderParts in separate AO groups so invisible morph forms don't shadow each other!
    tex_dir = bake_4k_textures(
        asset_name,
        meshes,
        mat_meta,
        resolution=4096,
        ao_samples=24,
        ao_bake_groups=[["Jorogumo_Body", "Jorogumo_MaidenSkirt"], ["Jorogumo_SpiderParts"]],
    )
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# 7. DEMON_ONDEKO (Hannya Mask + 5 Floating Taiko Drums, 50k-70k tris LOD0)
# ===========================================================================
def remaster_demon_ondeko() -> None:
    asset_name = "demon_ondeko"
    out_glb = OUT_GLB_ROOT / "demons" / f"{asset_name}.glb"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    setup_cycles_optix(bpy.context.scene)

    mesh = _find_mesh(meshes, "Demon_Ondeko_Mesh")
    sc = SculptAdder(mesh)

    hd_h, _ = get_bone_head_tail(arm, "Head")
    hb_h, _ = get_bone_head_tail(arm, "HairBack")
    rb_l, _ = get_bone_head_tail(arm, "RibbonL")
    rb_r, _ = get_bone_head_tail(arm, "RibbonR")
    hl_h, hl_t = get_bone_head_tail(arm, "HandL")
    hr_h, hr_t = get_bone_head_tail(arm, "HandR")

    # 1) 5 Detailed Floating Taiko War Drums on MonRing with brass studs, braided shimenawa rim & 3D raised mitsudomoe!
    ring_ctr = Vector((0.0, 0.36, 1.94))
    ring_r = 0.84
    # Braided golden shimenawa connective ring linking all 5 taiko drums
    sc.add_torus_ring(ring_ctr, Vector((0.0, 1.0, 0.0)), ring_r, 0.032, "Ondeko_Shimenawa", {"MonRing": 1.0}, major_segs=40, minor_segs=8, wave_amp=0.016, wave_freq=18)

    for di in range(5):
        # Imperial 5-drum semicircle arch behind Ondeko's back (from -75 deg to +75 deg over top)
        ang = math.radians(15.0 + di * 37.5)
        dc = ring_ctr + Vector((math.cos(ang) * ring_r, 0.0, math.sin(ang) * ring_r))
        drum_r = 0.21
        # Twin lacquered brass drum hoops front & back
        for y_off in (-0.11, 0.11):
            sc.add_torus_ring(dc + Vector((0.0, y_off, 0.0)), Vector((0.0, 1.0, 0.0)), drum_r, 0.022, "Ondeko_Gold", {"MonRing": 1.0}, major_segs=20, minor_segs=6)
            # 12 raised brass tack studs around drum rim
            for ti in range(12):
                ta = 2.0 * math.pi * ti / 12.0
                stud_p = dc + Vector((math.cos(ta) * (drum_r + 0.012), y_off * 0.72, math.sin(ta) * (drum_r + 0.012)))
                sc.add_faceted_orb(stud_p, 0.014, "Ondeko_Gold", {"MonRing": 1.0}, segs=6, rings=4)
            # Raised 3D Mitsudomoe triple-comma swirl emblem on drumhead!
            face_y = dc.y + (y_off * 1.12)
            for mi in range(3):
                base_a = 2.0 * math.pi * mi / 3.0
                c_pts = []
                for k in range(5):
                    ca = base_a + k * 0.42
                    cr = 0.045 + k * 0.024
                    c_pts.append(Vector((dc.x + math.cos(ca) * cr, face_y, dc.z + math.sin(ca) * cr)))
                sc.add_tube(c_pts, [0.028, 0.024, 0.018, 0.012, 0.005], "Ondeko_Drumhead", [{"MonRing": 1.0}] * 5, sides=6, flatten=0.45)

    # 2) Sculpted Hannya Mask expressive horn ridges & grinning gilded fangs
    for side in (-1.0, 1.0):
        h0 = hd_h + Vector((side * 0.14, -0.14, 0.24))
        h1 = h0 + Vector((side * 0.14, -0.06, 0.26))
        h2 = h1 + Vector((side * 0.08, 0.06, 0.24))
        sc.add_tube([h0, h1, h2], [0.048, 0.032, 0.008], "Ondeko_Horn", [{"Head": 1.0}] * 3, sides=8, ridge_amp=0.14, ridge_freq=6.0)
        # Raised Hannya brow & cheekbone arch
        br0 = hd_h + Vector((side * 0.03, -0.22, 0.14))
        br1 = hd_h + Vector((side * 0.14, -0.20, 0.18))
        br2 = hd_h + Vector((side * 0.22, -0.14, 0.12))
        sc.add_tube([br0, br1, br2], [0.022, 0.026, 0.016], "Ondeko_HannyaMask", [{"Head": 1.0}] * 3, sides=6)

    # 3) Iron-studded spiked war drumsticks (bachi) gripped in HandL & HandR
    for side, hbone, hh, ht in ((1.0, "HandL", hl_h, hl_t), (-1.0, "HandR", hr_h, hr_t)):
        # Stick extending up-forward from hand
        s0 = ht + Vector((0.0, 0.05, -0.18))
        s1 = ht + Vector((side * 0.04, -0.18, 0.15))
        s2 = ht + Vector((side * 0.06, -0.34, 0.42))
        sc.add_tube([s0, s1, s2], [0.026, 0.034, 0.048], "Ondeko_Wood", [{hbone: 1.0}] * 3, sides=8)
        sc.add_torus_ring(s2, (s2 - s1).normalized(), 0.052, 0.014, "Ondeko_Iron", {hbone: 1.0}, major_segs=14, minor_segs=6)
        # 6 iron spikes crowning each drumstick head
        for si in range(6):
            sa = 2.0 * math.pi * si / 6.0
            sp_dir = Vector((math.cos(sa), math.sin(sa) * 0.5, 0.35)).normalized()
            sc.add_tube([s2, s2 + sp_dir * 0.085], [0.014, 0.003], "Ondeko_Iron", [{hbone: 1.0}] * 2, sides=5)

    # 4) Wild cascading kabuki white lion-mane locks along Spring_Hair_01..03!
    for li in range(7):
        frac = (li / 6.0) * 2.0 - 1.0
        m0 = hb_h + Vector((frac * 0.26, 0.06, 0.12 - abs(frac) * 0.08))
        m1 = m0 + Vector((frac * 0.14, 0.20, -0.26))
        m2 = m1 + Vector((frac * 0.14, 0.24, -0.38))
        m3 = m2 + Vector((frac * 0.10, 0.22, -0.34))
        sc.add_ribbon([m0, m1, m2, m3], [0.14, 0.17, 0.13, 0.04], 0.028, [Vector((1.0, 0.0, 0.0))] * 4, "Ondeko_WhiteMane", [{"HairBack": 1.0}] * 4, width_segs=4, wave_amp=0.025)

    # 5) Festive braided shimenawa waist tassels along RibbonL/R & Spring_Tassel_01..03
    for side, rbone, rb in ((1.0, "RibbonL", rb_l), (-1.0, "RibbonR", rb_r)):
        pts = [
            rb + Vector((side * 0.05, 0.06, -0.02)),
            rb + Vector((side * 0.16, 0.18, -0.28)),
            rb + Vector((side * 0.24, 0.28, -0.56)),
            rb + Vector((side * 0.28, 0.36, -0.82)),
        ]
        sc.add_ribbon(pts, [0.12, 0.16, 0.14, 0.05], 0.020, [Vector((1.0, 0.0, 0.0))] * 4, "Ondeko_Robe", [{rbone: 1.0}] * 4, width_segs=4, wave_amp=0.020)
        sc.add_faceted_orb(pts[-1], 0.042, "Ondeko_Gold", {rbone: 1.0}, segs=10, rings=6)

    sc.commit()

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes)
    apply_subsurf_and_sculpt(meshes, target_min_tris=52000, target_max_tris=68000, disp_strength=0.0044)

    inject_spring_chains(
        arm,
        meshes,
        [
            {
                "prefix": "Spring_Hair",
                "parent": "HairBack",
                "points": [
                    hb_h + Vector((0.0, 0.06, 0.10)),
                    hb_h + Vector((0.0, 0.26, -0.18)),
                    hb_h + Vector((0.0, 0.48, -0.54)),
                    hb_h + Vector((0.0, 0.68, -0.88)),
                ],
                "radius": 0.52,
                "blend": 0.84,
                "mat_keywords": ["mane", "white"],
            },
            {
                "prefix": "Spring_Tassel",
                "parent": "RibbonL",
                "points": [
                    rb_l + Vector((0.05, 0.06, -0.02)),
                    rb_l + Vector((0.16, 0.18, -0.28)),
                    rb_l + Vector((0.24, 0.28, -0.56)),
                    rb_l + Vector((0.28, 0.36, -0.82)),
                ],
                "radius": 0.38,
                "blend": 0.82,
                "mat_keywords": ["robe", "shimenawa", "gold"],
            },
        ],
    )

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=1.0)
    tex_dir = bake_4k_textures(asset_name, meshes, mat_meta, resolution=4096, ao_samples=24)
    exp_mat = build_aaa_export_material(asset_name, tex_dir)
    finalize_meshes_and_generate_lods(meshes, exp_mat)
    export_aaa_glb(arm, out_glb)


# ===========================================================================
# Runner
# ===========================================================================
PIPELINE = [
    ("unit_hero_shiro", remaster_unit_hero_shiro),
    ("demon_akuryo", remaster_demon_akuryo),
    ("unit_hero_onijutsu", remaster_unit_hero_onijutsu),
    ("unit_hero_dzumamoto", remaster_unit_hero_dzumamoto),
    ("demon_suuiba", remaster_demon_suuiba),
    ("demon_jorogumo", remaster_demon_jorogumo),
    ("demon_ondeko", remaster_demon_ondeko),
]


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    only = None
    if "--only" in argv:
        idx = argv.index("--only")
        if idx + 1 < len(argv):
            only = argv[idx + 1]

    t_all = time.perf_counter()
    for name, fn in PIPELINE:
        if only and name != only:
            continue
        print(f"\n==================================================================")
        print(f"  STAGE 2 AAA 4K REMASTER: {name}")
        print(f"==================================================================")
        t0 = time.perf_counter()
        fn()
        print(f"  [DONE] {name} completed in {time.perf_counter() - t0:.1f}s!")
    print(f"\n=== ALL REQUESTED STAGE 2 HEROES/DEMONS COMPLETE in {time.perf_counter() - t_all:.1f}s! ===")


if __name__ == "__main__":
    main()
