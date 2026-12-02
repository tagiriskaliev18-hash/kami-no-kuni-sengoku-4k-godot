"""
Automated Verification Suite for Stage 3 (Worker 3B): All 16 Units
  - 11 Base Clan/Mythic Units
  - 5 Brand-New Unique Clan Units (Oda, Takeda, Tokugawa, Iga, Uesugi)

Validates:
  - All 16 remastered .glb files in godot_remaster/assets/raw_glb/units/
  - LOD0..LOD3 triangle budgets & monotonic LOD pyramid
  - Gameplay-critical mesh prefixes across _LOD0.._LOD3 (unit_villager Era1..4_Gear/ricehat/Tool_*/Carry_*,
    unit_terracotta_warrior TerracottaEyes, dual-skin Cavalry/Akazonae Horse+Rider)
  - Required Spring_* secondary physics bone chains
  - Exact NLA animation clip preservation vs source reference .glb (including merged dual-rig cavalry clips!)
  - All 80 baked 2048x2048 texture maps (albedo RGBA w/ true 0 A.D. team alpha mask,
    normal RGB OpenGL +Y, orm RGB, comic_mask RGBA, emission RGB)

Usage:
  python tools/godot_4k_pipeline/verify_units.py
  python tools/godot_4k_pipeline/verify_units.py unit_villager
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
OUT_GLB = ROOT / "godot_remaster" / "assets" / "raw_glb" / "units"
OUT_TEX = ROOT / "godot_remaster" / "assets" / "textures_4k"


UNIT_SPECS = [
    # --- Part 1: 11 Base Units ---
    {
        "name": "unit_villager",
        "src": "unit_villager",
        "min_lod0": 22000,
        "max_lod0": 28000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": [
            "Villager_Body",
            "Era1_Gear", "Era2_Gear", "Era3_Gear", "Era4_Gear",
            "ricehat",
            "Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife",
            "Carry_Wood", "Carry_Ore", "Carry_Grain",
        ],
        "req_bones": ["Spring_Tassel_01", "Spring_Tassel_02"],
        "req_anims": ["Idle", "Walk", "Run", "Attack", "Build", "Butcher", "Carry", "Chop", "Death", "Farm", "Forage", "Mine"],
    },
    {
        "name": "unit_ashigaru",
        "src": "unit_ashigaru",
        "min_lod0": 18000,
        "max_lod0": 24000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Ashigaru_Mesh"],
        "req_bones": [
            "Spring_Tassel_01", "Spring_Tassel_02", "Spring_Tassel_03",
            "Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03",
        ],
    },
    {
        "name": "unit_samurai",
        "src": "unit_samurai",
        "min_lod0": 22000,
        "max_lod0": 30000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Samurai_Mesh"],
        "req_bones": [
            "Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03",
            "Spring_Cloak_01", "Spring_Cloak_02", "Spring_Cloak_03",
        ],
    },
    {
        "name": "unit_yumi",
        "src": "unit_yumi",
        "min_lod0": 18000,
        "max_lod0": 24000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Yumi_Mesh"],
        "req_bones": ["Spring_Tassel_01", "Spring_Tassel_02", "Spring_Tassel_03"],
    },
    {
        "name": "unit_cavalry",
        "src": "unit_cavalry",
        "min_lod0": 26000,
        "max_lod0": 34000,
        "exp_skins": 2,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Cavalry_Horse", "Cavalry_Rider"],
        "req_bones": [
            "Spring_Tail_01", "Spring_Tail_02", "Spring_Tail_03",
            "Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03",
        ],
        "exact_anim_count": 5,
    },
    {
        "name": "unit_shinobi",
        "src": "unit_shinobi",
        "min_lod0": 18000,
        "max_lod0": 25000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Shinobi_Mesh"],
        "req_bones": [
            "Spring_Cloak_01", "Spring_Cloak_02", "Spring_Cloak_03",
            "Spring_Hair_01", "Spring_Hair_02",
        ],
    },
    {
        "name": "unit_sohei",
        "src": "unit_sohei",
        "min_lod0": 20000,
        "max_lod0": 28000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Sohei_Mesh"],
        "req_bones": [
            "Spring_Tassel_01", "Spring_Tassel_02", "Spring_Tassel_03",
            "Spring_Sleeve_L_01", "Spring_Sleeve_L_02",
            "Spring_Sleeve_R_01", "Spring_Sleeve_R_02",
        ],
    },
    {
        "name": "unit_teppo",
        "src": "unit_teppo",
        "min_lod0": 18000,
        "max_lod0": 25000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": True,
        "mesh_prefixes": ["Teppo_Mesh"],
        "req_bones": ["Spring_Tassel_01", "Spring_Tassel_02", "Spring_Tassel_03"],
    },
    {
        "name": "unit_daimyo",
        "src": "unit_daimyo",
        "min_lod0": 30000,
        "max_lod0": 36000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Daimyo_Mesh"],
        "req_bones": [
            "Spring_Cloak_01", "Spring_Cloak_02", "Spring_Cloak_03",
            "Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03",
        ],
    },
    {
        "name": "unit_ozutsu",
        "src": "unit_ozutsu",
        "min_lod0": 22000,
        "max_lod0": 30000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": True,
        "mesh_prefixes": ["Ozutsu_Mesh"],
        "req_bones": ["Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03"],
    },
    {
        "name": "unit_terracotta_warrior",
        "src": "unit_terracotta_warrior",
        "min_lod0": 20000,
        "max_lod0": 28000,
        "exp_skins": 1,
        "is_team_colored": False,
        "expect_emission": True,
        "mesh_prefixes": ["Terracotta_Warrior_Mesh", "TerracottaEyes"],
        "req_bones": ["Spring_Tassel_01", "Spring_Tassel_02", "Spring_Tassel_03"],
        "req_anims": ["Emerge", "Statue", "Awaken", "Idle", "Walk", "Run", "Attack", "Attack2", "Death"],
    },
    # --- Part 2: 5 Brand-New Unique Clan Units ---
    {
        "name": "unit_oda_tanegashima",
        "src": "unit_teppo",
        "min_lod0": 24000,
        "max_lod0": 35000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": True,
        "mesh_prefixes": ["OdaTanegashima_Mesh"],
        "req_bones": ["Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03"],
    },
    {
        "name": "unit_takeda_akazonae",
        "src": "unit_cavalry",
        "min_lod0": 24000,
        "max_lod0": 35000,
        "exp_skins": 2,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["Akazonae_Horse", "Akazonae_Rider"],
        "req_bones": [
            "Spring_Tail_01", "Spring_Tail_02", "Spring_Tail_03",
            "Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03",
        ],
        "exact_anim_count": 5,
    },
    {
        "name": "unit_tokugawa_hatamoto",
        "src": "unit_samurai",
        "min_lod0": 24000,
        "max_lod0": 35000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": False,
        "mesh_prefixes": ["TokugawaHatamoto_Mesh"],
        "req_bones": [
            "Spring_Cloak_01", "Spring_Cloak_02", "Spring_Cloak_03",
            "Spring_Sashimono_01", "Spring_Sashimono_02", "Spring_Sashimono_03",
        ],
    },
    {
        "name": "unit_iga_jonin",
        "src": "unit_shinobi",
        "min_lod0": 24000,
        "max_lod0": 35000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": True,
        "mesh_prefixes": ["IgaJonin_Mesh"],
        "req_bones": [
            "Spring_Cloak_01", "Spring_Cloak_02", "Spring_Cloak_03",
            "Spring_Hair_01", "Spring_Hair_02", "Spring_Hair_03",
        ],
    },
    {
        "name": "unit_uesugi_yamabushi",
        "src": "unit_sohei",
        "min_lod0": 24000,
        "max_lod0": 35000,
        "exp_skins": 1,
        "is_team_colored": True,
        "expect_emission": True,
        "mesh_prefixes": ["UesugiYamabushi_Mesh"],
        "req_bones": [
            "Spring_Sleeve_L_01", "Spring_Sleeve_L_02",
            "Spring_Sleeve_R_01", "Spring_Sleeve_R_02",
        ],
    },
]


def load_glb_json(path: Path) -> dict:
    with open(path, "rb") as f:
        magic, ver, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", f"Invalid GLB magic in {path}"
        clen, ctype = struct.unpack("<I4s", f.read(8))
        assert ctype == b"JSON", f"Missing JSON chunk in {path}"
        return json.loads(f.read(clen))


def verify_one_unit(spec: dict) -> list[str]:
    errors: list[str] = []
    name = spec["name"]
    glb_path = OUT_GLB / f"{name}.glb"
    src_path = SRC_MODELS / f"{spec['src']}.glb"
    tex_dir = OUT_TEX / name

    print(f"\n--- VERIFYING {name} ---")
    if not glb_path.exists():
        errors.append(f"{name}: missing GLB at {glb_path}")
        return errors

    src_gltf = load_glb_json(src_path)
    gltf = load_glb_json(glb_path)
    sz_mb = glb_path.stat().st_size / (1024 * 1024)

    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])
    skins = gltf.get("skins", [])
    anims = gltf.get("animations", [])

    # 1. Skins count check (catches broken dual-skin cavalry!)
    if len(skins) != spec["exp_skins"]:
        errors.append(f"{name}: skins={len(skins)} != expected {spec['exp_skins']}")

    # 2. Check mesh names, LOD0..LOD3 tri counts, attributes, zero Icosphere leak
    lod_tris = [0, 0, 0, 0]
    mesh_names: set[str] = set()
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
            for req_a in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT", "JOINTS_0", "WEIGHTS_0"):
                if req_a not in attrs:
                    errors.append(f"{name}: mesh '{mname}' missing attribute {req_a}")
        for li in range(4):
            if mname.endswith(f"_LOD{li}"):
                lod_tris[li] += tris

    for pref in spec["mesh_prefixes"]:
        for li in range(4):
            exp = f"{pref}_LOD{li}"
            if exp not in mesh_names:
                errors.append(f"{name}: missing contract LOD mesh '{exp}'")

    if not (spec["min_lod0"] <= lod_tris[0] <= spec["max_lod0"]):
        errors.append(f"{name}: LOD0 tris={lod_tris[0]:,} out of budget [{spec['min_lod0']:,}..{spec['max_lod0']:,}]")
    if not (lod_tris[0] > lod_tris[1] > lod_tris[2] > lod_tris[3] > 0):
        errors.append(f"{name}: non-monotonic LOD pyramid {lod_tris}")

    # 3. Check Spring_* bones
    joint_names: set[str] = set()
    for sk in skins:
        for j in sk.get("joints", []):
            joint_names.add(nodes[j].get("name", ""))
    all_node_names = {nd.get("name", "") for nd in nodes}
    for rb in spec["req_bones"]:
        if rb not in joint_names and rb not in all_node_names:
            errors.append(f"{name}: missing contract/spring bone '{rb}'")

    # 4. Check NLA animations match source
    src_anim_names = sorted(a.get("name", "") for a in src_gltf.get("animations", []))
    out_anim_names = sorted(a.get("name", "") for a in anims)
    req_anims = spec.get("req_anims", src_anim_names)
    for sa in req_anims:
        if sa not in out_anim_names:
            errors.append(f"{name}: missing NLA clip '{sa}' (have {out_anim_names})")
    if "exact_anim_count" in spec and len(out_anim_names) != spec["exact_anim_count"]:
        errors.append(f"{name}: animation count={len(out_anim_names)} != {spec['exact_anim_count']} (dual-rig merge check: {out_anim_names})")
    if spec["exp_skins"] == 2 and len(skins) == 2:
        s0_j = set(skins[0].get("joints", []))
        s1_j = set(skins[1].get("joints", []))
        for a in anims:
            c0 = sum(1 for ch in a.get("channels", []) if ch.get("target", {}).get("node") in s0_j)
            c1 = sum(1 for ch in a.get("channels", []) if ch.get("target", {}).get("node") in s1_j)
            if c0 == 0 or c1 == 0:
                errors.append(f"{name}: dual-rig clip '{a.get('name')}' not merged (skin0_ch={c0}, skin1_ch={c1})")

    # 5. Check all 5 baked 2048x2048 textures + 0 A.D. Team Color Alpha Mask
    tex_stats = []
    team_frac = 0.0
    em_max = 0.0
    for fname, exp_mode in (
        ("albedo.png", "RGBA"),
        ("normal.png", "RGB"),
        ("orm.png", "RGB"),
        ("comic_mask.png", "RGBA"),
        ("emission.png", "RGB"),
    ):
        tp = tex_dir / fname
        if not tp.exists():
            errors.append(f"{name}: missing 2K texture {tp}")
            continue
        with Image.open(tp) as im:
            if im.size != (2048, 2048):
                errors.append(f"{name}: {fname} size {im.size} != (2048, 2048)")
            if im.mode != exp_mode:
                errors.append(f"{name}: {fname} mode {im.mode} != {exp_mode}")
            arr = np.asarray(im.resize((512, 512), Image.BILINEAR), dtype=np.float32) / 255.0
            if fname == "albedo.png":
                if float(arr[:, :, :3].std()) < 0.02:
                    errors.append(f"{name}: albedo.png RGB appears flat/blank!")
                # Full-res check on alpha channel so tiny masks don't get averaged away
                a_full = np.asarray(im.getchannel("A"), dtype=np.float32) / 255.0
                team_frac = float((a_full < 0.5).mean())
                neutral_frac = float((a_full > 0.9).mean())
                if spec["is_team_colored"]:
                    if team_frac < 0.008:
                        errors.append(f"{name}: albedo.a missing clan team-color mask (frac<0.5 = {team_frac:.4f})")
                    if neutral_frac < 0.05:
                        errors.append(f"{name}: albedo.a missing neutral mask (frac>0.9 = {neutral_frac:.4f})")
                else:
                    if float(a_full.min()) < 0.99:
                        errors.append(f"{name}: exempt unit has albedo.a < 0.99 (min={a_full.min():.3f})")
            elif fname == "normal.png":
                if float(arr[:, :, 2].mean()) < 0.72:
                    errors.append(f"{name}: normal.png suspicious +Z mean={arr[:,:,2].mean():.3f}")
            elif fname == "orm.png":
                ao_m = float(arr[:, :, 0].mean())
                if ao_m < 0.15 or ao_m > 0.995:
                    errors.append(f"{name}: orm.png suspicious AO mean={ao_m:.3f}")
            elif fname == "comic_mask.png":
                if float(arr[:, :, 0].std()) < 0.01:
                    errors.append(f"{name}: comic_mask.png cavity channel appears flat!")
            elif fname == "emission.png":
                em_full = np.asarray(im, dtype=np.float32) / 255.0
                em_max = float(em_full.max())
                if spec["expect_emission"] and em_max < 0.35:
                    errors.append(f"{name}: emission.png expected glow but max={em_max:.3f}")
            tex_stats.append(f"{fname[:-4]}={im.size[0]}({im.mode})")

    print(
        f"  GLB ({sz_mb:.2f} MB) | Skins={len(skins)} | LOD0={lod_tris[0]:,} LOD1={lod_tris[1]:,} LOD2={lod_tris[2]:,} LOD3={lod_tris[3]:,}"
    )
    print(
        f"  Joints={len(joint_names)} (Spring={sum(1 for j in joint_names if j.startswith('Spring_'))}) | "
        f"NLA({len(out_anim_names)}): {out_anim_names}"
    )
    print(f"  2K Maps: {', '.join(tex_stats)} | TeamAlphaFrac={team_frac:.3f} | EmMax={em_max:.2f}")
    return errors


def main() -> None:
    only = set(sys.argv[1].split(",")) if len(sys.argv) > 1 else None
    all_errors: list[str] = []
    checked = 0
    for spec in UNIT_SPECS:
        if only and spec["name"] not in only:
            continue
        all_errors.extend(verify_one_unit(spec))
        checked += 1

    print("\n==================================================================")
    if all_errors:
        print(f"VERIFICATION FAILED ({len(all_errors)} issues across {checked} units):")
        for e in all_errors:
            print("  [FAIL]", e)
        sys.exit(1)
    else:
        print(f"VERIFICATION PASSED: {checked}/{checked} UNITS 100% ZERO ERRORS!")


if __name__ == "__main__":
    main()
