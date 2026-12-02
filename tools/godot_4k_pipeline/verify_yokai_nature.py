"""
Stage 3 — Worker 3C Automated Verification Suite (21 Assets: 4 Yokai, 5 Animals, 4 Trees, 3 Resources, 5 Props).

Validates every exported .glb in:
  - godot_remaster/assets/raw_glb/yokai_animals/ (9 GLBs)
  - godot_remaster/assets/raw_glb/nature_props/  (12 GLBs)
and all 105 baked 2048x2048 PNG maps in:
  - godot_remaster/assets/textures_4k/<name>/{albedo,normal,orm,comic_mask,emission}.png

Usage:
  python tools/godot_4k_pipeline/verify_yokai_nature.py
  python tools/godot_4k_pipeline/verify_yokai_nature.py tree_sakura
"""

from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC_MODELS = ROOT / "game" / "public" / "assets" / "models"
OUT_GLB = ROOT / "godot_remaster" / "assets" / "raw_glb"
OUT_TEX = ROOT / "godot_remaster" / "assets" / "textures_4k"


SPECS: list[dict] = [
    # --- Part 1: 4 Mythic Yokai ---
    {
        "name": "yokai_oni",
        "subdir": "yokai_animals",
        "min_lod0": 35000,
        "max_lod0": 45000,
        "skinned": True,
        "mesh_prefixes": ["Yokai_Oni_Body", "Yokai_Oni_Details"],
        "req_bones": ["Head", "Jaw", "Weapon", "Spring_Hair_01", "Spring_Hair_02", "Spring_Hair_03"],
        "req_emission": True,
        "req_sss": False,
        "req_metallic": True,
    },
    {
        "name": "yokai_tengu",
        "subdir": "yokai_animals",
        "min_lod0": 32000,
        "max_lod0": 42000,
        "skinned": True,
        "mesh_prefixes": ["Yokai_Tengu_Details", "Yokai_Tengu_Skin", "Yokai_Tengu_Wings"],
        "req_bones": ["Head", "Fan", "Wing_L1", "Wing_L3", "Wing_R1", "Wing_R3", "Spring_Tail_01", "Spring_Tail_02", "Spring_Tail_03"],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "yokai_kitsune",
        "subdir": "yokai_animals",
        "min_lod0": 34000,
        "max_lod0": 44000,
        "skinned": True,
        "mesh_prefixes": ["Yokai_Kitsune_Mesh"],
        "req_bones": [
            "Head", "Orb0", "Orb4", "Tail4_B",
            "Spring_Tail_C_01", "Spring_Tail_C_02", "Spring_Tail_C_03",
            "Spring_Tail_L_01", "Spring_Tail_L_02", "Spring_Tail_L_03",
            "Spring_Tail_R_01", "Spring_Tail_R_02", "Spring_Tail_R_03",
        ],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "yokai_kappa",
        "subdir": "yokai_animals",
        "min_lod0": 30000,
        "max_lod0": 38000,
        "skinned": True,
        "mesh_prefixes": ["Yokai_Kappa_Mesh"],
        "req_bones": ["Head", "Jaw", "Tail", "Spring_Hair_01", "Spring_Tail_01", "Spring_Tassel_01"],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": False,
    },
    # --- Part 2: 5 Fauna & Sacred Wolf ---
    {
        "name": "animal_amaterasu_wolf",
        "subdir": "yokai_animals",
        "min_lod0": 24000,
        "max_lod0": 30000,
        "skinned": True,
        "mesh_prefixes": ["Skeleton", "Amaterasu_SolarReflector", "Amaterasu_SolarFlames"],
        "req_bones": ["Head", "Tail4", "Spring_Tail_01", "Spring_Tail_02", "Spring_Tail_03"],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": True,
    },
    {
        "name": "animal_deer",
        "subdir": "yokai_animals",
        "min_lod0": 15000,
        "max_lod0": 20000,
        "skinned": True,
        "mesh_prefixes": ["deerskin", "Deer_Antlers"],
        "req_bones": ["Deer01_Head-node", "prop-antler-node"],
        "req_emission": False,
        "req_sss": False,
        "req_metallic": False,
    },
    {
        "name": "animal_fox",
        "subdir": "yokai_animals",
        "min_lod0": 14000,
        "max_lod0": 19000,
        "skinned": True,
        "mesh_prefixes": ["Skeleton"],
        "req_bones": ["Head", "Tail4", "Spring_Tail_01", "Spring_Tail_02"],
        "req_emission": False,
        "req_sss": False,
        "req_metallic": False,
    },
    {
        "name": "animal_wolf",
        "subdir": "yokai_animals",
        "min_lod0": 15000,
        "max_lod0": 20000,
        "skinned": True,
        "mesh_prefixes": ["Skeleton"],
        "req_bones": ["Head", "Tail4", "Spring_Tail_01", "Spring_Tail_02"],
        "req_emission": False,
        "req_sss": False,
        "req_metallic": False,
    },
    {
        "name": "animal_sheep",
        "subdir": "yokai_animals",
        "min_lod0": 12000,
        "max_lod0": 17000,
        "skinned": True,
        "mesh_prefixes": ["sheep-Geometry-mesh"],
        "req_bones": ["ThreeBagsFull", "Head", "Tail"],
        "req_emission": False,
        "req_sss": False,
        "req_metallic": False,
    },
    # --- Part 3: 4 Hero Trees (Spherical-Normal Cloud Canopies) ---
    {
        "name": "tree_sakura",
        "subdir": "nature_props",
        "min_lod0": 18000,
        "max_lod0": 32000,
        "skinned": False,
        "mesh_prefixes": ["Sakura_Trunk", "Sakura_Blossom_Canopy"],
        "exact_mesh_families": 2,
        "req_bones": [],
        "req_emission": False,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "tree_maple",
        "subdir": "nature_props",
        "min_lod0": 18000,
        "max_lod0": 32000,
        "skinned": False,
        "mesh_prefixes": ["Maple_Trunk", "Maple_Leaves_Canopy"],
        "exact_mesh_families": 2,
        "req_bones": [],
        "req_emission": False,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "tree_bamboo",
        "subdir": "nature_props",
        "min_lod0": 18000,
        "max_lod0": 32000,
        "skinned": False,
        "mesh_prefixes": ["Bamboo_Trunk", "Bamboo_Leaf_Canopy"],
        "exact_mesh_families": 2,
        "req_bones": [],
        "req_emission": False,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "tree_pine",
        "subdir": "nature_props",
        "min_lod0": 18000,
        "max_lod0": 32000,
        "skinned": False,
        "mesh_prefixes": ["Pine_Trunk", "Pine_Needle_Canopy"],
        "exact_mesh_families": 2,
        "req_bones": [],
        "req_emission": False,
        "req_sss": True,
        "req_metallic": False,
    },
    # --- Part 4: 3 Resources & 5 Valley Props ---
    {
        "name": "res_gold_mine",
        "subdir": "nature_props",
        "min_lod0": 22000,
        "max_lod0": 30000,
        "skinned": False,
        "mesh_prefixes": ["GoldMine_GraniteOutcrop", "SpiritCrystal_AmberSpires", "SpiritCrystal_SakuraSpires"],
        "req_bones": [],
        "req_emission": True,
        "req_sss": False,
        "req_metallic": True,
    },
    {
        "name": "res_stone_mine",
        "subdir": "nature_props",
        "min_lod0": 18000,
        "max_lod0": 26000,
        "skinned": False,
        "mesh_prefixes": ["StoneMine_QuarryRock"],
        "req_bones": [],
        "req_emission": False,
        "req_sss": False,
        "req_metallic": False,
    },
    {
        "name": "res_berry_bush",
        "subdir": "nature_props",
        "min_lod0": 14000,
        "max_lod0": 20000,
        "skinned": False,
        "mesh_prefixes": ["Berry_Branches", "Berry_Canopy"],
        "req_bones": [],
        "req_emission": False,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "prop_torii_gate",
        "subdir": "nature_props",
        "min_lod0": 24000,
        "max_lod0": 34000,
        "skinned": False,
        "mesh_prefixes": ["Torii_Gate_Main", "Torii_Chochin_Lanterns"],
        "req_bones": [],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": True,
    },
    {
        "name": "prop_drum_bridge",
        "subdir": "nature_props",
        "min_lod0": 28000,
        "max_lod0": 38000,
        "skinned": False,
        "mesh_prefixes": ["Bridge_TimberDeck", "Bridge_VermilionRails", "Bridge_GoldenGiboshi"],
        "req_bones": [],
        "req_emission": False,
        "req_sss": False,
        "req_metallic": True,
    },
    {
        "name": "prop_stone_lantern",
        "subdir": "nature_props",
        "min_lod0": 16000,
        "max_lod0": 24000,
        "skinned": False,
        "mesh_prefixes": ["Lantern_Granite", "Lantern_AmberCore"],
        "req_bones": [],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "prop_jizo_shrine",
        "subdir": "nature_props",
        "min_lod0": 18000,
        "max_lod0": 26000,
        "skinned": False,
        "mesh_prefixes": ["JizoShrine_Structure", "JizoShrine_LanternCandles"],
        "req_bones": [],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": False,
    },
    {
        "name": "prop_chochin_stand",
        "subdir": "nature_props",
        "min_lod0": 20000,
        "max_lod0": 28000,
        "skinned": False,
        "mesh_prefixes": ["ChochinStand_Frame", "ChochinStand_ChochinLantern"],
        "req_bones": [],
        "req_emission": True,
        "req_sss": True,
        "req_metallic": True,
    },
]


def load_glb_json(path: Path) -> dict:
    with open(path, "rb") as f:
        magic, ver, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", f"Invalid GLB magic in {path}"
        clen, ctype = struct.unpack("<I4s", f.read(8))
        assert ctype == b"JSON", f"Missing JSON chunk in {path}"
        return json.loads(f.read(clen))


def verify_one_asset(spec: dict) -> tuple[list[str], dict]:
    errors: list[str] = []
    name = spec["name"]
    glb_path = OUT_GLB / spec["subdir"] / f"{name}.glb"
    src_path = SRC_MODELS / f"{name}.glb"
    tex_dir = OUT_TEX / name

    summary = {
        "name": name,
        "subdir": spec["subdir"],
        "lod_tris": [0, 0, 0, 0],
        "joints": 0,
        "springs": 0,
        "nla": [],
        "sz_mb": 0.0,
        "tex_ok": False,
        "sss_max": 0.0,
        "em_max": 0.0,
        "met_max": 0.0,
    }

    if not glb_path.exists():
        errors.append(f"{name}: missing GLB at {glb_path}")
        return errors, summary

    src_gltf = load_glb_json(src_path)
    gltf = load_glb_json(glb_path)
    summary["sz_mb"] = glb_path.stat().st_size / (1024 * 1024)

    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])
    skins = gltf.get("skins", [])
    anims = gltf.get("animations", [])

    req_attrs = ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT", "JOINTS_0", "WEIGHTS_0") if spec["skinned"] else ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT")

    lod_tris = [0, 0, 0, 0]
    mesh_names: set[str] = set()
    families: set[str] = set()

    for nd in nodes:
        if "mesh" not in nd:
            continue
        mname = nd.get("name", "")
        mesh_names.add(mname)
        if "icosphere" in mname.lower():
            errors.append(f"{name}: leaked dummy mesh node '{mname}'")
        m = meshes[nd["mesh"]]
        tris = 0
        for prim in m.get("primitives", []):
            idx = prim.get("indices")
            if idx is not None:
                tris += accessors[idx]["count"] // 3
            attrs = prim.get("attributes", {})
            for req_a in req_attrs:
                if req_a not in attrs:
                    errors.append(f"{name}: mesh '{mname}' missing attribute {req_a}")
        for li in range(4):
            sfx = f"_LOD{li}"
            if mname.endswith(sfx):
                lod_tris[li] += tris
                families.add(mname[: -len(sfx)])

    summary["lod_tris"] = lod_tris

    for pref in spec["mesh_prefixes"]:
        for li in range(4):
            exp = f"{pref}_LOD{li}"
            if exp not in mesh_names:
                errors.append(f"{name}: missing contract LOD mesh '{exp}' (have {sorted(mesh_names)})")

    if "exact_mesh_families" in spec and len(families) != spec["exact_mesh_families"]:
        errors.append(f"{name}: expected exactly {spec['exact_mesh_families']} mesh families, got {len(families)}: {sorted(families)}")

    if not (spec["min_lod0"] <= lod_tris[0] <= spec["max_lod0"]):
        errors.append(f"{name}: LOD0 tris={lod_tris[0]:,} out of budget [{spec['min_lod0']:,}..{spec['max_lod0']:,}]")
    if not (lod_tris[0] > lod_tris[1] > lod_tris[2] > lod_tris[3] > 0):
        errors.append(f"{name}: non-monotonic LOD pyramid {lod_tris}")

    # Joints & Spring_* bones
    joint_names: set[str] = set()
    for sk in skins:
        for j in sk.get("joints", []):
            joint_names.add(nodes[j].get("name", ""))
    all_node_names = {nd.get("name", "") for nd in nodes}
    summary["joints"] = len(joint_names)
    summary["springs"] = sum(1 for j in joint_names if j.startswith("Spring_"))

    # Preserve all source bones on skinned assets
    if spec["skinned"]:
        src_nodes = src_gltf.get("nodes", [])
        src_joints = {src_nodes[j].get("name", "") for sk in src_gltf.get("skins", []) for j in sk.get("joints", [])}
        missing_src_joints = sorted(src_joints - joint_names - all_node_names)
        if missing_src_joints:
            errors.append(f"{name}: lost source bones: {missing_src_joints}")

    for rb in spec["req_bones"]:
        if rb not in joint_names and rb not in all_node_names:
            errors.append(f"{name}: missing contract/spring bone '{rb}'")

    # NLA animations parity vs source
    src_anim_names = sorted(a.get("name", "") for a in src_gltf.get("animations", []))
    out_anim_names = sorted(a.get("name", "") for a in anims)
    summary["nla"] = out_anim_names
    for sa in src_anim_names:
        if sa not in out_anim_names:
            errors.append(f"{name}: missing NLA clip '{sa}' (have {out_anim_names})")

    # Verify all 5 baked 2048x2048 textures
    tex_ok_count = 0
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
            if im.size != (2048, 2048):
                errors.append(f"{name}: {fname} size {im.size} != (2048, 2048)")
            if im.mode != exp_mode:
                errors.append(f"{name}: {fname} mode {im.mode} != {exp_mode}")
            arr = np.asarray(im.resize((512, 512), Image.BILINEAR), dtype=np.float32) / 255.0
            if fname == "albedo.png":
                if float(arr[:, :, :3].std()) < 0.015:
                    errors.append(f"{name}: albedo.png appears flat/blank (std={arr[:,:,:3].std():.4f})")
                a_min = float(arr[:, :, 3].min())
                if a_min < 0.98:
                    errors.append(f"{name}: albedo.png alpha min={a_min:.3f} < 0.98 (must be 1.0, no team tint!)")
            elif fname == "normal.png":
                nz = float(arr[:, :, 2].mean())
                if nz < 0.72:
                    errors.append(f"{name}: normal.png suspicious +Z mean={nz:.3f}")
            elif fname == "orm.png":
                ao_m = float(arr[:, :, 0].mean())
                if ao_m < 0.12 or ao_m > 0.995:
                    errors.append(f"{name}: orm.png suspicious AO mean={ao_m:.3f}")
                met_p = float(np.percentile(arr[:, :, 2], 99.5))
                summary["met_max"] = met_p
                if spec["req_metallic"] and met_p < 0.50:
                    errors.append(f"{name}: orm.png metallic 99.5p={met_p:.3f} < 0.50")
            elif fname == "comic_mask.png":
                if float(arr[:, :, 0].std()) < 0.01:
                    errors.append(f"{name}: comic_mask.png cavity channel appears flat!")
                sss_p = float(np.percentile(arr[:, :, 3], 99.0))
                summary["sss_max"] = sss_p
                if spec["req_sss"] and sss_p < 0.80:
                    errors.append(f"{name}: comic_mask.png SSS 99p={sss_p:.3f} < 0.80")
            elif fname == "emission.png":
                em_max = float(arr.max())
                summary["em_max"] = em_max
                if spec["req_emission"] and em_max < 0.35:
                    errors.append(f"{name}: emission.png max={em_max:.3f} < 0.35 on glowing asset!")
            tex_ok_count += 1

    summary["tex_ok"] = tex_ok_count == 5
    return errors, summary


def main() -> None:
    only = sys.argv[1] if len(sys.argv) > 1 else None
    all_errors: list[str] = []
    summaries: list[dict] = []

    for spec in SPECS:
        if only and spec["name"] != only:
            continue
        errs, summ = verify_one_asset(spec)
        all_errors.extend(errs)
        summaries.append(summ)

    print("\n| # | Asset | Folder | LOD0 | LOD1 | LOD2 | LOD3 | Joints (Spring) | NLA Clips | Size MB | 2K Maps | SSS/Em/Met |")
    print("|---|-------|--------|-----:|-----:|-----:|-----:|----------------:|-----------|--------:|:-------:|------------|")
    for idx, s in enumerate(summaries, start=1):
        lt = s["lod_tris"]
        nla_s = f"{len(s['nla'])} ({','.join(s['nla'])})" if s["nla"] else "0 (static)"
        j_s = f"{s['joints']} ({s['springs']})" if s["joints"] else "0"
        t_s = "5/5 OK" if s["tex_ok"] else "FAIL"
        print(
            f"| {idx:2d} | `{s['name']}.glb` | `{s['subdir']}` | {lt[0]:,} | {lt[1]:,} | {lt[2]:,} | {lt[3]:,} "
            f"| {j_s} | {nla_s} | {s['sz_mb']:.2f} | {t_s} | {s['sss_max']:.2f}/{s['em_max']:.2f}/{s['met_max']:.2f} |"
        )

    print("\n==================================================================")
    if all_errors:
        print(f"VERIFICATION FAILED ({len(all_errors)} issues across {len(summaries)} assets):")
        for e in all_errors:
            print("  [FAIL]", e)
        sys.exit(1)
    else:
        print(f"VERIFICATION PASSED: {len(summaries)}/{len(summaries)} ASSETS — 100% ZERO ERRORS!")


if __name__ == "__main__":
    main()
