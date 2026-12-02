"""
Worker 3C companion entry point for yokai_oni (fixes Weapon dict argument on Kanabo torus ring
and reuses all core helpers & atomic RTX 4060 GPU lock from remaster_yokai_nature.py).
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import SRC_MODELS_DIR, SculptAdder, get_bone_head_tail, import_reference_glb
from remaster_yokai_nature import (
    _find_mesh,
    _make_procedural_material,
    _standard_finish_pipeline,
)


def remaster_yokai_oni() -> None:
    asset_name = "yokai_oni"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    details = _find_mesh(meshes, "Yokai_Oni_Details")

    _make_procedural_material("Mat_OniHornSculpt", (0.14, 0.11, 0.09), (0.72, 0.62, 0.44), roughness=0.40, noise_scale=16.0)
    _make_procedural_material("Mat_OniManeSculpt", (0.04, 0.03, 0.05), (0.16, 0.05, 0.08), roughness=0.62, noise_scale=22.0)
    _make_procedural_material("Mat_KanaboSteelSculpt", (0.12, 0.13, 0.16), (0.28, 0.29, 0.34), roughness=0.28, metallic=0.90, noise_scale=28.0)
    _make_procedural_material("Mat_KanaboEmberSculpt", (1.0, 0.36, 0.04), (1.0, 0.72, 0.12), roughness=0.18, metallic=0.35, emission=(1.0, 0.45, 0.05), emission_strength=3.2)
    _make_procedural_material("Mat_OniTigerSculpt", (0.82, 0.48, 0.10), (0.10, 0.06, 0.04), roughness=0.68, noise_scale=18.0)
    _make_procedural_material("Mat_OniGoldSculpt", (0.85, 0.64, 0.18), (0.98, 0.80, 0.28), roughness=0.20, metallic=0.92, noise_scale=24.0)

    sc = SculptAdder(details)
    h_head, _ = get_bone_head_tail(arm, "Head")
    h_jaw, _ = get_bone_head_tail(arm, "Jaw")
    h_pelvis, _ = get_bone_head_tail(arm, "Pelvis")
    h_spine2, _ = get_bone_head_tail(arm, "Spine2")
    h_weap, _ = get_bone_head_tail(arm, "Weapon")

    # 1. Jagged spiraled twin Oni horns + tusk fangs
    for side in (-1.0, 1.0):
        hp0 = h_head + Vector((side * 0.11, -0.08, 0.19))
        hp1 = hp0 + Vector((side * 0.09, -0.07, 0.15))
        hp2 = hp1 + Vector((side * 0.10, -0.02, 0.17))
        hp3 = hp2 + Vector((side * 0.03, 0.06, 0.16))
        sc.add_tube([hp0, hp1, hp2, hp3], [0.055, 0.042, 0.026, 0.007], "Mat_OniHornSculpt", [{"Head": 1.0}] * 4, sides=10, ridge_amp=0.16, ridge_freq=6.0, twist=2.2 * side)
        bh0 = h_head + Vector((side * 0.16, -0.05, 0.14))
        bh1 = bh0 + Vector((side * 0.10, -0.02, 0.09))
        sc.add_tube([bh0, bh1], [0.028, 0.006], "Mat_OniHornSculpt", [{"Head": 1.0}] * 2, sides=8)
        t0 = h_jaw + Vector((side * 0.065, -0.07, -0.01))
        t1 = t0 + Vector((side * 0.018, -0.025, 0.065))
        sc.add_tube([t0, t1], [0.020, 0.004], "Mat_OniHornSculpt", [{"Jaw": 1.0}] * 2, sides=6)

    # 2. Wild flowing sumi-e flame mane sweeping down back of Head (Spring_Hair_01..03)
    for mi in range(9):
        frac = (mi / 8.0) * 2.0 - 1.0
        mx = frac * 0.24
        mz = 0.22 - abs(frac) * 0.08
        m_pts = [
            h_head + Vector((mx * 0.65, 0.07, mz)),
            h_head + Vector((mx * 0.95, 0.24, mz - 0.12)),
            h_head + Vector((mx * 1.18, 0.36, mz - 0.38)),
            h_head + Vector((mx * 1.05, 0.44, mz - 0.68)),
            h_head + Vector((mx * 0.85, 0.48, mz - 0.95)),
        ]
        sc.add_ribbon(
            m_pts,
            [0.095, 0.115, 0.095, 0.060, 0.016],
            0.024,
            [Vector((1.0, 0.0, 0.0))] * 5,
            "Mat_OniManeSculpt",
            [{"Head": 1.0}, {"Head": 0.8, "Neck": 0.2}, {"Neck": 0.6, "Spine2": 0.4}, {"Spine2": 1.0}, {"Spine2": 1.0}],
            width_segs=4,
            wave_amp=0.018,
        )

    # 3. Heavy iron-studded Kanabo war club bands, pyramidal studs & glowing ember cracks
    w_dir = Vector((0.0, -0.94, 0.34)).normalized()
    w_u = Vector((1.0, 0.0, 0.0))
    w_v = w_dir.cross(w_u).normalized()
    for ring_i in range(6):
        dist = 0.35 + ring_i * 0.22
        rc = h_weap + w_dir * dist
        rr = 0.075 + ring_i * 0.012
        sc.add_torus_ring(rc, w_dir, rr, 0.016, "Mat_KanaboSteelSculpt", {"Weapon": 1.0}, major_segs=16, minor_segs=6)
        for si in range(8):
            ang = math.tau * si / 8.0 + ring_i * 0.39
            r_dir = (w_u * math.cos(ang) + w_v * math.sin(ang)).normalized()
            sb = rc + r_dir * rr
            st = sb + r_dir * 0.055
            sc.add_tube([sb, st], [0.022, 0.004], "Mat_KanaboSteelSculpt", [{"Weapon": 1.0}] * 2, sides=6)
    for ei in range(4):
        ang = math.tau * ei / 4.0 + 0.2
        r_dir = (w_u * math.cos(ang) + w_v * math.sin(ang)).normalized()
        ep = [h_weap + w_dir * (0.55 + k * 0.25) + r_dir * (0.088 + k * 0.016) for k in range(4)]
        sc.add_tube(ep, [0.010, 0.014, 0.014, 0.006], "Mat_KanaboEmberSculpt", [{"Weapon": 1.0}] * 4, sides=5)

    # 4. Giant Juzu prayer beads around chest + Tiger-pelt loincloth drapes on Pelvis
    for bi in range(12):
        ang = math.tau * bi / 12.0
        bc = h_spine2 + Vector((math.cos(ang) * 0.34, math.sin(ang) * 0.24 - 0.06, 0.12 - abs(math.cos(ang)) * 0.06))
        sc.add_faceted_orb(bc, 0.048, "Mat_OniGoldSculpt" if bi % 3 == 0 else "Mat_JuzuWood_V2", {"Spine2": 1.0}, segs=10, rings=8)

    for side in (-1.0, 1.0):
        for fi in range(3):
            p0 = h_pelvis + Vector((side * (0.28 + fi * 0.06), -0.05 + fi * 0.09, 0.04))
            p1 = p0 + Vector((side * 0.08, 0.02, -0.22))
            p2 = p1 + Vector((side * 0.06, 0.05, -0.24))
            sc.add_ribbon([p0, p1, p2], [0.14, 0.16, 0.10], 0.018, [Vector((0.0, 1.0, 0.0))] * 3, "Mat_OniTigerSculpt", [{"Pelvis": 1.0}] * 3, width_segs=3, wave_amp=0.015)

    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Hair",
            "parent": "Head",
            "points": [
                h_head + Vector((0.0, 0.14, 0.14)),
                h_head + Vector((0.0, 0.28, -0.08)),
                h_head + Vector((0.0, 0.40, -0.40)),
                h_head + Vector((0.0, 0.48, -0.78)),
            ],
            "radius": 0.42,
            "blend": 0.80,
            "mat_keywords": ["hair", "mane"],
        },
        {
            "prefix": "Spring_Tassel_L",
            "parent": "Pelvis",
            "points": [
                h_pelvis + Vector((0.32, 0.05, 0.0)),
                h_pelvis + Vector((0.38, 0.08, -0.22)),
                h_pelvis + Vector((0.42, 0.10, -0.45)),
            ],
            "radius": 0.26,
            "blend": 0.72,
            "mat_keywords": ["tiger", "cord", "shimenawa"],
        },
        {
            "prefix": "Spring_Tassel_R",
            "parent": "Pelvis",
            "points": [
                h_pelvis + Vector((-0.32, 0.05, 0.0)),
                h_pelvis + Vector((-0.38, 0.08, -0.22)),
                h_pelvis + Vector((-0.42, 0.10, -0.45)),
            ],
            "radius": 0.26,
            "blend": 0.72,
            "mat_keywords": ["tiger", "cord", "shimenawa"],
        },
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=35000,
        target_max_tris=45000,
        disp_strength=0.0038,
        spring_chains=spring_chains,
        emission_boosts=[("eyeamber", 3.8, None), ("ember", 3.2, None)],
        mat_comic_rules=[
            (["skin"], {"ink": 0.84, "hatch": 0.56, "sss": 0.62}),
            (["mane", "hair"], {"ink": 0.90, "hatch": 0.72, "sss": 0.28}),
            (["kanabo", "iron", "steel", "gold"], {"ink": 0.88, "hatch": 0.42, "sss": 0.04}),
            (["ember", "eye"], {"ink": 0.25, "hatch": 0.05, "sss": 0.90}),
        ],
    )


if __name__ == "__main__":
    remaster_yokai_oni()
