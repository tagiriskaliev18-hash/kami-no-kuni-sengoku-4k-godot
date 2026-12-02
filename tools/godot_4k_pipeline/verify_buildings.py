"""
Automated Verification Suite for Stage 3A: All 22 Japanese Buildings & Era Modules.

Validates:
  - All 22 remastered .glb files in godot_remaster/assets/raw_glb/buildings/
  - LOD0 triangle count strictly inside target budget + strictly monotonic LOD0 > LOD1 > LOD2 > LOD3 > 0
  - Required glTF mesh attributes (POSITION, NORMAL, TEXCOORD_0, TANGENT) & zero Icosphere leaks
  - Critical gameplay & architectural contracts:
      * bldg_jp_gate: GateDoor_L Empty pivot @ (-1.55, 0, 0) parenting GateDoor_L_LOD0..3;
                      GateDoor_R Empty pivot @ (+1.55, 0, 0) parenting GateDoor_R_LOD0..3;
                      Gate_Structure_LOD0..3
      * bldg_jp_tc & bldg_jp_shrine: Komainu pair LOD0 tris >= 20,000 combined!
      * Chochin/Lantern mesh preserved on TC, Shrine & Demon Barracks for Godot SSS
      * water_wheel preserved on bldg_jp_forge
  - All 22 x 5 = 110 baked PNG texture maps in godot_remaster/assets/textures_4k/<name>/:
      * Exact resolution (4096x4096 landmarks, 2048x2048 secondary/era modules)
      * Exact modes (albedo RGBA, normal RGB, orm RGB, comic_mask RGBA, emission RGB)
      * OpenGL +Y tangent normal sanity, healthy AO mean, non-flat albedo & cavity
      * 0 A.D. team-color alpha mask presence (alpha < 0.5) on team-colored buildings
      * Vivid emission glow verification on emissive landmarks & forges

Usage:
  python tools/godot_4k_pipeline/verify_buildings.py
  python tools/godot_4k_pipeline/verify_buildings.py bldg_jp_gate bldg_jp_tc
"""

from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT_GLB = ROOT / "godot_remaster" / "assets" / "raw_glb" / "buildings"
OUT_TEX = ROOT / "godot_remaster" / "assets" / "textures_4k"


BUILDING_SPECS = [
    # --- 7 Major 4K Landmarks ---
    dict(
        name="bldg_jp_castle", tex=4096, min_lod0=72000, max_lod0=88000,
        req_prefixes=["Castle_Main"], expect_team=True, expect_em=True,
    ),
    dict(
        name="bldg_jp_tc", tex=4096, min_lod0=65000, max_lod0=80000,
        req_prefixes=["TC_Main", "TC_Komainu_Agyo", "TC_Komainu_Ungyo", "TC_Chochin_Lanterns"],
        min_komainu_tris=20000, expect_team=True, expect_em=True,
    ),
    dict(
        name="bldg_jp_shrine", tex=4096, min_lod0=60000, max_lod0=75000,
        req_prefixes=["Shrine_Main", "Shrine_Komainu_Agyo", "Shrine_Komainu_Ungyo", "Shrine_ChochinGlow"],
        min_komainu_tris=20000, expect_team=True, expect_em=True,
    ),
    dict(
        name="bldg_jp_dojo", tex=4096, min_lod0=48000, max_lod0=62000,
        req_prefixes=["Dojo_Main", "Dojo_Katanakake_Tate_Court", "Dojo_Katanakake_Tate_Front"],
        expect_team=True, expect_em=True,
    ),
    dict(
        name="bldg_jp_hero_altar", tex=4096, min_lod0=46000, max_lod0=60000,
        req_prefixes=["HeroAltar_Main"], expect_team=True, expect_em=True,
    ),
    dict(
        name="bldg_jp_demon_barracks", tex=4096, min_lod0=50000, max_lod0=65000,
        req_prefixes=["DemonBarracks_Main", "DemonBarracks_ChochinGlow"],
        expect_team=True, expect_em=True,
    ),
    dict(
        name="bldg_jp_gate", tex=4096, min_lod0=46000, max_lod0=60000,
        req_prefixes=["Gate_Structure", "GateDoor_L", "GateDoor_R"],
        check_gate_pivots=True, expect_team=True, expect_em=True,
    ),
    # --- 15 Secondary Buildings & Era Modules ---
    dict(name="bldg_jp_house", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["House_Main"], expect_team=True, expect_em=True),
    dict(name="bldg_jp_archery", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Archery_Main"], expect_team=True, expect_em=False),
    dict(name="bldg_jp_stable", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Stable_Main"], expect_team=True, expect_em=False),
    dict(name="bldg_jp_forge", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Forge_Main", "water_wheel"], expect_team=True, expect_em=True),
    dict(name="bldg_jp_market", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Market_Main"], expect_team=True, expect_em=True),
    dict(name="bldg_jp_mill", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Mill_Main"], expect_team=True, expect_em=True),
    dict(name="bldg_jp_lumber", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Lumber_Main"], expect_team=True, expect_em=False),
    dict(name="bldg_jp_mining", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Mining_Main"], expect_team=True, expect_em=True),
    dict(name="bldg_jp_tower", tex=2048, min_lod0=30000, max_lod0=48000, req_prefixes=["Tower_Main"], expect_team=True, expect_em=True),
    dict(name="bldg_jp_farm", tex=2048, min_lod0=18000, max_lod0=35000, req_prefixes=["Farm_Paddy"], expect_team=False, expect_em=False),
    dict(name="bldg_jp_wall", tex=2048, min_lod0=18000, max_lod0=35000, req_prefixes=["Wall_Main"], expect_team=True, expect_em=False),
    dict(name="era3_pagoda_tier", tex=2048, min_lod0=18000, max_lod0=35000, req_prefixes=["Era3_Pagoda_Tier"], expect_team=False, expect_em=False),
    dict(name="era4_tenshu_crown", tex=2048, min_lod0=20000, max_lod0=35000, req_prefixes=["Era4_Tenshu_Crown"], expect_team=False, expect_em=True),
    dict(name="era_forge_tatara", tex=2048, min_lod0=18000, max_lod0=35000, req_prefixes=["Era_Forge_Tatara"], expect_team=False, expect_em=True),
    dict(name="bldg_scaffolding", tex=2048, min_lod0=18000, max_lod0=35000, req_prefixes=["Scaffolding_Main"], expect_team=True, expect_em=False),
]


def load_glb_json(path: Path) -> dict:
    with open(path, "rb") as f:
        magic, ver, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", f"Invalid GLB magic in {path}"
        clen, ctype = struct.unpack("<I4s", f.read(8))
        assert ctype == b"JSON", f"Missing JSON chunk in {path}"
        return json.loads(f.read(clen))


def verify_one(spec: dict) -> tuple[list[str], dict]:
    errors: list[str] = []
    name = spec["name"]
    glb_path = OUT_GLB / f"{name}.glb"
    tex_dir = OUT_TEX / name
    row = {
        "name": name,
        "tex": spec["tex"],
        "mb": 0.0,
        "lods": [0, 0, 0, 0],
        "team_pct": 0.0,
        "em_max": 0.0,
        "status": "OK",
    }

    if not glb_path.exists():
        errors.append(f"{name}: missing GLB {glb_path}")
        row["status"] = "MISSING"
        return errors, row

    gltf = load_glb_json(glb_path)
    row["mb"] = glb_path.stat().st_size / (1024 * 1024)

    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])

    lod_tris = [0, 0, 0, 0]
    mesh_names: set[str] = set()
    komainu_lod0_tris = 0
    node_by_name = {nd.get("name", ""): (ni, nd) for ni, nd in enumerate(nodes)}

    for nd in nodes:
        if "mesh" not in nd:
            continue
        mname = nd.get("name", "")
        mesh_names.add(mname)
        if "icosphere" in mname.lower():
            errors.append(f"{name}: leaked dummy mesh '{mname}'")
        m = meshes[nd["mesh"]]
        tris = 0
        for prim in m.get("primitives", []):
            idx = prim.get("indices")
            if idx is not None:
                tris += accessors[idx]["count"] // 3
            attrs = prim.get("attributes", {})
            for req_a in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT"):
                if req_a not in attrs:
                    errors.append(f"{name}: mesh '{mname}' missing attribute {req_a}")
        for li in range(4):
            if mname.endswith(f"_LOD{li}"):
                lod_tris[li] += tris
                if li == 0 and "komainu" in mname.lower():
                    komainu_lod0_tris += tris

    row["lods"] = lod_tris

    for pref in spec["req_prefixes"]:
        for li in range(4):
            exp = f"{pref}_LOD{li}"
            if exp not in mesh_names:
                errors.append(f"{name}: missing LOD mesh '{exp}'")

    if not (spec["min_lod0"] <= lod_tris[0] <= spec["max_lod0"]):
        errors.append(f"{name}: LOD0 tris={lod_tris[0]:,} out of budget [{spec['min_lod0']:,}..{spec['max_lod0']:,}]")
    if not (lod_tris[0] > lod_tris[1] > lod_tris[2] > lod_tris[3] > 0):
        errors.append(f"{name}: non-monotonic LOD pyramid {lod_tris}")

    # Komainu high-poly museum sculpture budget check (TC & Shrine)
    if spec.get("min_komainu_tris", 0) > 0:
        if komainu_lod0_tris < spec["min_komainu_tris"]:
            errors.append(f"{name}: Komainu combined LOD0 tris={komainu_lod0_tris:,} < {spec['min_komainu_tris']:,}")

    # Critical GateDoor_L / GateDoor_R pivot & articulated hierarchy contract check
    if spec.get("check_gate_pivots"):
        for dname, exp_x in (("GateDoor_L", -1.55), ("GateDoor_R", 1.55)):
            if dname not in node_by_name:
                errors.append(f"{name}: missing hinge pivot node '{dname}'")
                continue
            _, pnd = node_by_name[dname]
            tr = pnd.get("translation", [0.0, 0.0, 0.0])
            if abs(tr[0] - exp_x) > 0.05 or abs(tr[1]) > 0.05 or abs(tr[2]) > 0.05:
                errors.append(f"{name}: pivot '{dname}' translation={tr} expected ~[{exp_x}, 0, 0]")
            child_names = {nodes[ci].get("name", "") for ci in pnd.get("children", [])}
            for li in range(4):
                exp_c = f"{dname}_LOD{li}"
                if exp_c not in child_names:
                    errors.append(f"{name}: pivot '{dname}' missing child '{exp_c}' (children={sorted(child_names)})")

    # Verify all 5 baked PNG texture maps
    exp_sz = (spec["tex"], spec["tex"])
    for fname, exp_mode in (
        ("albedo.png", "RGBA"),
        ("normal.png", "RGB"),
        ("orm.png", "RGB"),
        ("comic_mask.png", "RGBA"),
        ("emission.png", "RGB"),
    ):
        tp = tex_dir / fname
        if not tp.exists():
            errors.append(f"{name}: missing texture {tp}")
            continue
        with Image.open(tp) as im:
            if im.size != exp_sz:
                errors.append(f"{name}: {fname} size {im.size} != {exp_sz}")
            if im.mode != exp_mode:
                errors.append(f"{name}: {fname} mode {im.mode} != {exp_mode}")
            small = np.asarray(im.resize((512, 512), Image.BILINEAR), dtype=np.float32) / 255.0
            if fname == "normal.png":
                if float(small[:, :, 2].mean()) < 0.70:
                    errors.append(f"{name}: normal.png suspicious +Z mean={small[:, :, 2].mean():.3f}")
            elif fname == "albedo.png":
                if float(small[:, :, :3].std()) < 0.015:
                    errors.append(f"{name}: albedo.png appears flat/blank!")
                team_pct = float((small[:, :, 3] < 0.5).mean() * 100.0)
                row["team_pct"] = team_pct
                if spec["expect_team"] and team_pct < 0.05:
                    errors.append(f"{name}: albedo.png missing team-color alpha mask (a<0.5 = {team_pct:.3f}%)")
            elif fname == "orm.png":
                ao_m = float(small[:, :, 0].mean())
                if ao_m < 0.12 or ao_m > 0.995:
                    errors.append(f"{name}: orm.png suspicious AO mean={ao_m:.3f}")
            elif fname == "comic_mask.png":
                if float(small[:, :, 0].std()) < 0.008:
                    errors.append(f"{name}: comic_mask.png cavity appears flat!")
            elif fname == "emission.png":
                em_max = float(small.max())
                row["em_max"] = em_max
                if spec["expect_em"] and em_max < 0.30:
                    errors.append(f"{name}: emission.png expected glowing features but max={em_max:.3f}")

    if errors:
        row["status"] = "FAIL"
    return errors, row


def main() -> None:
    targets = set(sys.argv[1:])
    specs = [s for s in BUILDING_SPECS if not targets or s["name"] in targets]

    all_errors: list[str] = []
    rows: list[dict] = []
    for sp in specs:
        errs, row = verify_one(sp)
        all_errors.extend(errs)
        rows.append(row)

    print("\n==========================================================================================================")
    print(f"{'Asset':24s} | {'Res':4s} | {'MB':5s} | {'LOD0':>7s} | {'LOD1':>6s} | {'LOD2':>5s} | {'LOD3':>4s} | {'TeamA%':>6s} | {'EmMax':>5s} | Status")
    print("----------------------------------------------------------------------------------------------------------")
    for r in rows:
        l0, l1, l2, l3 = r["lods"]
        print(
            f"{r['name']:24s} | {r['tex']:4d} | {r['mb']:5.2f} | {l0:7,d} | {l1:6,d} | {l2:5,d} | {l3:4,d} | "
            f"{r['team_pct']:5.1f}% | {r['em_max']:5.2f} | {r['status']}"
        )
    print("==========================================================================================================")

    if all_errors:
        print(f"\nVERIFICATION FAILED ({len(all_errors)} issue(s)):")
        for e in all_errors:
            print("  [FAIL]", e)
        sys.exit(1)
    else:
        print(f"\nVERIFICATION PASSED: ALL {len(rows)}/{len(rows)} BUILDING ASSETS + {len(rows)*5} MAPS 100% CLEAN!")


if __name__ == "__main__":
    main()
