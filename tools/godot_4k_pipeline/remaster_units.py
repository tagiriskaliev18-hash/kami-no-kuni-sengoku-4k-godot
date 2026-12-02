"""
Stage 3 (Worker 3B): Blender 5.3 AAA Remaster of All 16 Units
  - 11 Base Clan/Mythic Units
  - 5 Brand-New Unique Clan Units (Oda, Takeda, Tokugawa, Iga, Uesugi)

Outputs:
  - Lean glTF 2.0 (.glb) with _LOD0.._LOD3, Spring_* secondary physics bones,
    and preserved NLA tracks -> godot_remaster/assets/raw_glb/units/<name>.glb
  - 5 Baked 2048x2048 PBR + Ukiyo-e Comic Texture Maps ->
    godot_remaster/assets/textures_4k/<name>/{albedo,normal,orm,comic_mask,emission}.png
    with true per-texel 0 A.D. Team Color Alpha Masking (albedo.a=0 on clan banners/cloth/trim,
    albedo.a=1 on skin/steel/gold/wood; full alpha=1.0 on unit_terracotta_warrior).

Concurrency Safety (RTX 4060 8 GB):
  Uses atomic cross-process lockfile tools/godot_4k_pipeline/.optix_gpu.lock ONLY
  around Cycles GPU baking passes so CPU sculpting/subsurf/LOD/export runs 100% in parallel.

Usage:
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_units.py
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_units.py -- --only unit_villager
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_units.py -- --only unit_cavalry,unit_takeda_akazonae
"""

from __future__ import annotations

import math
import os
import sys
import time
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

# Ensure local imports work when launched via Blender --python
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import (
    OUT_GLB_ROOT,
    OUT_TEX_ROOT,
    SRC_MODELS_DIR,
    SculptAdder,
    _image_to_numpy,
    _linear_to_srgb,
    _make_bake_proxy,
    _save_numpy_png,
    _set_bake_target_image,
    _wire_proxy_emit_mode,
    apply_subsurf_and_sculpt,
    build_aaa_export_material,
    build_unified_uv_atlas,
    convert_tris_to_quads,
    enhance_materials_for_baking,
    ensure_material,
    export_aaa_glb,
    finalize_meshes_and_generate_lods,
    find_bone_ci,
    get_bone_head_tail,
    get_mesh_tri_count,
    inject_spring_chains,
    preserve_source_uvs_and_wire_materials,
    set_active_and_select,
    setup_cycles_optix,
)

OPTIX_LOCK_PATH = SCRIPT_DIR / ".optix_gpu.lock"
TEX_SIZE = 2048


# ===========================================================================
# 1. Atomic Cross-Process GPU Lockfile (ONLY wraps Cycles GPU baking!)
# ===========================================================================
class OptixGpuLock:
    """Atomic O_CREAT|O_EXCL lockfile around RTX 4060 Cycles GPU baking with 300s stale recovery."""

    def __init__(self, lock_path: Path = OPTIX_LOCK_PATH, stale_timeout: float = 300.0):
        self.lock_path = lock_path
        self.stale_timeout = stale_timeout

    def __enter__(self) -> "OptixGpuLock":
        waited = 0.0
        while True:
            try:
                fd = os.open(str(self.lock_path), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                try:
                    os.write(fd, f"pid={os.getpid()} worker=3B time={time.time():.1f}\n".encode("utf-8"))
                finally:
                    os.close(fd)
                if waited >= 1.0:
                    print(f"[GPU Lock] Acquired after waiting {waited:.1f}s", flush=True)
                return self
            except FileExistsError:
                try:
                    age = time.time() - self.lock_path.stat().st_mtime
                    if age > self.stale_timeout:
                        print(f"[GPU Lock] Clearing stale lock (age={age:.0f}s > {self.stale_timeout:.0f}s)", flush=True)
                        try:
                            os.unlink(self.lock_path)
                        except OSError:
                            pass
                        continue
                except FileNotFoundError:
                    continue
                time.sleep(1.0)
                waited += 1.0
                if int(waited) % 20 == 0:
                    print(f"[GPU Lock] Waiting for RTX 4060 OptiX GPU ({waited:.0f}s)...", flush=True)

    def __exit__(self, exc_type, exc_val, exc_tb) -> bool:
        try:
            os.unlink(self.lock_path)
        except OSError:
            pass
        return False


# ===========================================================================
# 2. Multi-Armature Safe Import, Bone-to-Skin Conversion, & Export Helpers
# ===========================================================================
def import_unit_glb(glb_path: Path) -> tuple[list[bpy.types.Object], list[bpy.types.Object], dict]:
    """
    Import reference .glb supporting single OR dual armatures (unit_cavalry!),
    strip dummy Icosphere bone display shapes, lock ALL NLA tracks & Blender 5.3 Action Slots,
    and reset ALL armatures cleanly to Rest Pose.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))

    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.parent is None and len(obj.material_slots) == 0 and "Icosphere" in obj.name:
            mesh_data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh_data and mesh_data.users == 0:
                bpy.data.meshes.remove(mesh_data)

    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    for m in meshes:
        if m.data.name.startswith("Cube"):
            m.data.name = m.name

    nla_names: list[str] = []
    for arm in armatures:
        if arm.animation_data:
            ad = arm.animation_data
            if ad.action is not None:
                existing_acts = {s.action for t in ad.nla_tracks for s in t.strips if s.action}
                if ad.action not in existing_acts:
                    tr = ad.nla_tracks.new()
                    tr.name = ad.action.name
                    f0 = int(ad.action.frame_range[0])
                    st = tr.strips.new(ad.action.name, f0, ad.action)
                    if hasattr(st, "action_slot") and hasattr(ad.action, "slots") and len(ad.action.slots) > 0:
                        st.action_slot = ad.action.slots[0]
                ad.action = None

            for tr in ad.nla_tracks:
                tr.mute = False
                for st in tr.strips:
                    st.mute = False
                    if st.action:
                        nla_names.append(st.action.name)
                        if hasattr(st, "action_slot") and st.action_slot is None and hasattr(st.action, "slots") and len(st.action.slots) > 0:
                            st.action_slot = st.action.slots[0]

        for pb in arm.pose.bones:
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)

    bpy.context.view_layer.update()
    info = {
        "armatures": [a.name for a in armatures],
        "orig_meshes": [m.name for m in meshes],
        "orig_tris": sum(get_mesh_tri_count(m) for m in meshes),
        "orig_nla": sorted(set(nla_names)),
    }
    print(
        f"[Import Unit] {glb_path.name}: arms={info['armatures']} meshes={len(meshes)} "
        f"orig_tris={info['orig_tris']} nla={len(info['orig_nla'])}",
        flush=True,
    )
    return armatures, meshes, info


def convert_bone_parented_to_skinned(mesh_obj: bpy.types.Object) -> None:
    """
    Convert a BONE-parented prop mesh in Rest Pose into an Armature-skinned mesh bound 100%
    to its parent_bone. Preserves animation mathematically to <1e-6m while enabling unified
    single-mesh merging and smooth Spring_* secondary physics weight painting!
    """
    if mesh_obj.parent is None or mesh_obj.parent.type != "ARMATURE":
        return
    arm = mesh_obj.parent
    if mesh_obj.parent_type != "BONE":
        return
    pbone = mesh_obj.parent_bone
    if not pbone or pbone not in arm.data.bones:
        return

    bpy.context.view_layer.update()
    xform = arm.matrix_world.inverted() @ mesh_obj.matrix_world
    mesh_obj.data.transform(xform)
    if xform.determinant() < 0.0:
        bm = bmesh.new()
        bm.from_mesh(mesh_obj.data)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(mesh_obj.data)
        bm.free()

    mesh_obj.parent = arm
    mesh_obj.parent_type = "OBJECT"
    mesh_obj.parent_bone = ""
    mesh_obj.matrix_parent_inverse = Matrix.Identity(4)
    mesh_obj.matrix_basis = Matrix.Identity(4)

    mesh_obj.vertex_groups.clear()
    vg = mesh_obj.vertex_groups.new(name=pbone)
    n_verts = len(mesh_obj.data.vertices)
    if n_verts > 0:
        vg.add(list(range(n_verts)), 1.0, "REPLACE")

    if not any(md.type == "ARMATURE" for md in mesh_obj.modifiers):
        amod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
        amod.object = arm
    mesh_obj.data.update()


def join_skinned_meshes(objs: list[bpy.types.Object], target_name: str, arm: bpy.types.Object) -> bpy.types.Object:
    """Safely join multiple skinned meshes sharing the same Armature while preserving UVSource & vertex groups."""
    valid = [o for o in objs if o and o.name in bpy.data.objects]
    if not valid:
        raise RuntimeError(f"No valid meshes to join for {target_name}")

    # Normalize UV layer name BEFORE join so UV channels don't split!
    for o in valid:
        uvs = o.data.uv_layers
        if not uvs:
            uvs.new(name="UVSource")
        elif "UVSource" not in uvs:
            uvs[0].name = "UVSource"
        for uv in list(uvs):
            if uv.name != "UVSource":
                uvs.remove(uv)
        uvs["UVSource"].active = True
        uvs["UVSource"].active_render = True

        # Ensure exact armature-local rest identity transform
        if (o.matrix_local - Matrix.Identity(4)).median_scale > 1e-4 or o.matrix_local.to_translation().length > 1e-4:
            xform = arm.matrix_world.inverted() @ o.matrix_world
            o.data.transform(xform)
            o.parent = arm
            o.parent_type = "OBJECT"
            o.matrix_parent_inverse = Matrix.Identity(4)
            o.matrix_basis = Matrix.Identity(4)

    if len(valid) > 1:
        set_active_and_select(valid, active=valid[0])
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active if len(valid) > 1 else valid[0]
    joined.name = target_name
    joined.data.name = target_name
    joined.parent = arm
    joined.parent_type = "OBJECT"
    joined.matrix_parent_inverse = Matrix.Identity(4)
    joined.matrix_basis = Matrix.Identity(4)

    # Ensure exactly one clean Armature modifier
    for md in list(joined.modifiers):
        if md.type == "ARMATURE":
            joined.modifiers.remove(md)
    amod = joined.modifiers.new(name="Armature", type="ARMATURE")
    amod.object = arm
    joined.data.update()
    return joined


def remove_mesh_objs(meshes: list[bpy.types.Object], drop_substrings: list[str]) -> list[bpy.types.Object]:
    """Delete source prop meshes that are being completely replaced on bespoke unique clan units."""
    kept: list[bpy.types.Object] = []
    for m in meshes:
        low = m.name.lower()
        if any(sub.lower() in low for sub in drop_substrings):
            md = m.data
            bpy.data.objects.remove(m, do_unlink=True)
            if md and md.users == 0:
                bpy.data.meshes.remove(md)
        else:
            kept.append(m)
    return kept


def export_unit_glb(armatures: list[bpy.types.Object], out_glb: Path) -> None:
    """Reset ALL armatures to Rest Pose with unmuted NLA tracks, then export lean AAA .glb."""
    for arm in armatures:
        if arm.animation_data:
            arm.animation_data.action = None
            for tr in arm.animation_data.nla_tracks:
                tr.mute = False
                for st in tr.strips:
                    st.mute = False
                    if hasattr(st, "action_slot") and st.action_slot is None and st.action and hasattr(st.action, "slots") and len(st.action.slots) > 0:
                        st.action_slot = st.action.slots[0]
        for pb in arm.pose.bones:
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()
    export_aaa_glb(armatures[0] if armatures else None, out_glb)


# ===========================================================================
# 3. Bespoke Unit Material Palette + Team Color Alpha Tracking
# ===========================================================================
def register_unit_mat(
    team_alpha_map: dict[str, float],
    name: str,
    base_color: tuple[float, float, float],
    roughness: float = 0.42,
    metallic: float = 0.0,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    team_alpha: float = 1.0,
) -> str:
    """Create/fetch a named sculpting material and register its exact 0 A.D. team-color alpha (0=clan, 1=neutral)."""
    mat = ensure_material(name, base_color, roughness, metallic, emission, emission_strength)
    team_alpha_map[mat.name] = float(team_alpha)
    return mat.name


def init_shared_unit_materials() -> dict[str, float]:
    """Register rich Sengoku ukiyo-e materials with exact team-color alpha tags."""
    ta: dict[str, float] = {}
    # Neutral metals, lacquers, woods, fabrics, bone, emissives (team_alpha = 1.0)
    register_unit_mat(ta, "Mat_UnitGold", (0.86, 0.66, 0.19), roughness=0.26, metallic=0.88, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitBrass", (0.78, 0.57, 0.20), roughness=0.30, metallic=0.84, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitBronze", (0.48, 0.34, 0.18), roughness=0.38, metallic=0.76, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitSteel", (0.64, 0.67, 0.72), roughness=0.25, metallic=0.90, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitIron", (0.24, 0.25, 0.28), roughness=0.44, metallic=0.80, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitLacquerBlack", (0.055, 0.052, 0.065), roughness=0.24, metallic=0.18, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitLacquerScarlet", (0.66, 0.075, 0.065), roughness=0.26, metallic=0.14, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitLacquerCrimson", (0.52, 0.045, 0.055), roughness=0.28, metallic=0.16, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitCedarWood", (0.24, 0.13, 0.065), roughness=0.66, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitBamboo", (0.58, 0.46, 0.22), roughness=0.58, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitStraw", (0.68, 0.56, 0.28), roughness=0.80, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitLeather", (0.22, 0.14, 0.09), roughness=0.62, metallic=0.04, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitWashiWhite", (0.90, 0.87, 0.80), roughness=0.72, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitYakMane", (0.92, 0.90, 0.86), roughness=0.76, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitMidnightCloth", (0.075, 0.078, 0.115), roughness=0.76, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitIvory", (0.86, 0.81, 0.68), roughness=0.45, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitConchShell", (0.84, 0.72, 0.56), roughness=0.42, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitTerracottaClay", (0.54, 0.34, 0.23), roughness=0.78, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitQinBronze", (0.34, 0.42, 0.30), roughness=0.44, metallic=0.72, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitSkin", (0.74, 0.54, 0.42), roughness=0.58, metallic=0.0, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitOniAmethyst", (0.36, 0.065, 0.24), roughness=0.30, metallic=0.14, team_alpha=1.0)
    register_unit_mat(ta, "Mat_UnitHorseHair", (0.11, 0.075, 0.055), roughness=0.70, metallic=0.0, team_alpha=1.0)

    # Team-Colored Materials (team_alpha = 0.0 -> multiplied cleanly by u_player_color in Godot!)
    # Use bright crisp parchment/ivory/silver albedo so u_player_color renders rich and saturated!
    register_unit_mat(ta, "Mat_TeamBannerCloth", (0.92, 0.90, 0.86), roughness=0.70, metallic=0.0, team_alpha=0.0)
    register_unit_mat(ta, "Mat_TeamCloakSilk", (0.86, 0.84, 0.82), roughness=0.66, metallic=0.0, team_alpha=0.0)
    register_unit_mat(ta, "Mat_TeamTasselSilk", (0.94, 0.90, 0.86), roughness=0.62, metallic=0.0, team_alpha=0.0)
    register_unit_mat(ta, "Mat_TeamOdoshiLace", (0.84, 0.82, 0.80), roughness=0.52, metallic=0.08, team_alpha=0.0)
    register_unit_mat(ta, "Mat_TeamLacquerTrim", (0.82, 0.80, 0.78), roughness=0.30, metallic=0.22, team_alpha=0.0)
    register_unit_mat(ta, "Mat_TeamScarf", (0.88, 0.86, 0.84), roughness=0.68, metallic=0.0, team_alpha=0.0)

    # Glowing Emissives (team_alpha = 1.0)
    register_unit_mat(
        ta, "Mat_EmberGlow", (1.0, 0.46, 0.08), roughness=0.30, metallic=0.0,
        emission=(1.0, 0.42, 0.06), emission_strength=2.2, team_alpha=1.0,
    )
    register_unit_mat(
        ta, "Mat_VenomGlow", (0.18, 0.96, 0.36), roughness=0.20, metallic=0.10,
        emission=(0.12, 1.0, 0.32), emission_strength=2.2, team_alpha=1.0,
    )
    register_unit_mat(
        ta, "Mat_OniEyeGlow", (1.0, 0.14, 0.56), roughness=0.15, metallic=0.0,
        emission=(1.0, 0.12, 0.58), emission_strength=2.2, team_alpha=1.0,
    )
    register_unit_mat(
        ta, "Mat_SpiritOrbGlow", (0.36, 0.90, 1.0), roughness=0.12, metallic=0.0,
        emission=(0.28, 0.86, 1.0), emission_strength=2.2, team_alpha=1.0,
    )
    register_unit_mat(
        ta, "Mat_OfudaRadiant", (1.0, 0.93, 0.68), roughness=0.55, metallic=0.0,
        emission=(1.0, 0.82, 0.34), emission_strength=1.5, team_alpha=1.0,
    )
    register_unit_mat(
        ta, "Mat_TerracottaEyeGlow", (1.0, 0.84, 0.24), roughness=0.18, metallic=0.0,
        emission=(1.0, 0.72, 0.14), emission_strength=2.2, team_alpha=1.0,
    )
    return ta


# ===========================================================================
# 4. Cycles OptiX 2K Texture Baker with True Per-Texel Team-Color Alpha Mask
#    & Isolated (target, occluder) AO Bake Groups + Atomic GPU Lock
# ===========================================================================
def _image_has_real_alpha(img: bpy.types.Image | None) -> bool:
    if img is None or img.size[0] <= 0:
        return False
    buf = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    a = buf[3::4]
    return bool(a.min() < 0.985)


def _wire_proxy_team_alpha(
    mats: list[bpy.types.Material],
    team_alpha_map: dict[str, float],
    is_team_colored: bool,
    img_alpha_cache: dict[str, bool],
) -> None:
    """
    Connect each proxy material's output to an Emission shader emitting the EXACT
    0 A.D. team-color alpha mask:
      - 0.0 -> full clan team tint in Godot
      - 1.0 -> neutral material (skin, steel, gold, wood, terracotta)
      - source RGBA texture -> exact per-pixel source alpha channel!
    """
    for mat in mats:
        if not mat or not mat.node_tree:
            continue
        nt = mat.node_tree
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not out or not bsdf:
            continue

        for n in list(nt.nodes):
            if n.name.startswith("__BK_"):
                nt.nodes.remove(n)

        surf_in = out.inputs["Surface"]
        for lk in list(surf_in.links):
            nt.links.remove(lk)

        em = nt.nodes.new("ShaderNodeEmission")
        em.name = "__BK_Emit"
        em.inputs["Strength"].default_value = 1.0
        nt.links.new(em.outputs["Emission"], surf_in)

        if not is_team_colored:
            em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
            continue

        # Strip .001 copy suffix to check explicit team_alpha_map registration
        base_mname = mat.name.split(".00")[0] if ".00" in mat.name and mat.name not in team_alpha_map else mat.name
        if mat.name in team_alpha_map:
            v = team_alpha_map[mat.name]
            em.inputs["Color"].default_value = (v, v, v, 1.0)
            continue
        if base_mname in team_alpha_map:
            v = team_alpha_map[base_mname]
            em.inputs["Color"].default_value = (v, v, v, 1.0)
            continue

        # Check source TEX_IMAGE linked to Base Color for preserved 0 A.D. RGBA team mask
        bc = bsdf.inputs["Base Color"]
        tex_node = None
        if bc.is_linked:
            src_n = bc.links[0].from_node
            if src_n.type == "TEX_IMAGE":
                tex_node = src_n
            else:
                # Walk one hop upstream in case of Mix/ColorRamp/HSV node
                for inp in src_n.inputs:
                    if inp.is_linked and inp.links[0].from_node.type == "TEX_IMAGE":
                        tex_node = inp.links[0].from_node
                        break

        if tex_node is not None and tex_node.image is not None:
            iname = tex_node.image.name
            if iname not in img_alpha_cache:
                img_alpha_cache[iname] = _image_has_real_alpha(tex_node.image)
            if img_alpha_cache[iname]:
                # Ensure straight alpha so color/alpha stay uncorrupted
                tex_node.image.alpha_mode = "STRAIGHT"
                comb = nt.nodes.new("ShaderNodeCombineColor")
                comb.name = "__BK_TAComb"
                nt.links.new(tex_node.outputs["Alpha"], comb.inputs["Red"])
                nt.links.new(tex_node.outputs["Alpha"], comb.inputs["Green"])
                nt.links.new(tex_node.outputs["Alpha"], comb.inputs["Blue"])
                nt.links.new(comb.outputs["Color"], em.inputs["Color"])
                continue

        # Fallback: neutral material (skin/wood/metal/stone props without RGBA mask -> 1.0)
        em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)


def bake_unit_textures_2k(
    asset_name: str,
    meshes: list[bpy.types.Object],
    mat_meta: dict[str, dict],
    team_alpha_map: dict[str, float],
    resolution: int = TEX_SIZE,
    is_team_colored: bool = True,
    isolated_ao_passes: list[tuple[list[str], list[str]]] | None = None,
) -> Path:
    """
    Bake all 5 2048x2048 maps on RTX 4060 Cycles OptiX under atomic GPU lockfile:
      - albedo.png      (2048x2048 RGBA sRGB, true per-texel 0 A.D. team-color alpha!)
      - normal.png      (2048x2048 RGB Linear OpenGL +X +Y +Z tangent-space)
      - orm.png         (2048x2048 RGB Linear: R=AO, G=Roughness, B=Metallic)
      - comic_mask.png  (2048x2048 RGBA Linear: R=Cavity, G=Ink, B=Hatch, A=SSS)
      - emission.png    (2048x2048 RGB sRGB)

    isolated_ao_passes: list of (target_mesh_names, occluder_mesh_names) so mutually
    exclusive meshes (unit_villager Era1..4_Gear & Tools) NEVER cast false dark shadows
    onto the body or onto each other!
    """
    t0 = time.perf_counter()
    scene = bpy.context.scene
    out_dir = OUT_TEX_ROOT / asset_name
    out_dir.mkdir(parents=True, exist_ok=True)

    # Pre-scan source image alpha on CPU before acquiring GPU lock
    img_alpha_cache: dict[str, bool] = {}
    for img in bpy.data.images:
        if img.size[0] > 0:
            img_alpha_cache[img.name] = _image_has_real_alpha(img)

    # Hide real meshes from Cycles rays during bake
    orig_hide_render = {o.name: o.hide_render for o in bpy.data.objects}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = True

    proxy = _make_bake_proxy(meshes, "__AAA_BakeProxy")
    proxy.hide_render = False

    proxy_mats: list[bpy.types.Material] = []
    for idx, sl in enumerate(proxy.material_slots):
        if sl.material:
            orig_name = sl.material.name
            cm = sl.material.copy()
            proxy.material_slots[idx].material = cm
            proxy_mats.append(cm)
            if orig_name in mat_meta:
                mat_meta[cm.name] = mat_meta[orig_name]
            if orig_name in team_alpha_map:
                team_alpha_map[cm.name] = team_alpha_map[orig_name]

    bake_img = bpy.data.images.new(
        name="__AAA_BakeBuffer",
        width=resolution,
        height=resolution,
        alpha=True,
        float_buffer=True,
        is_data=True,
    )
    bake_img.colorspace_settings.name = "Non-Color"
    _set_bake_target_image(proxy_mats, bake_img)

    def run_bake(
        bake_type: str,
        samples: int,
        clear: bool = True,
        obj: bpy.types.Object = proxy,
        margin: int = 10,
    ) -> np.ndarray:
        scene.cycles.samples = samples
        set_active_and_select([obj], active=obj)
        kwargs = dict(
            type=bake_type,
            margin=margin,
            margin_type="EXTEND",
            use_clear=clear,
            uv_layer="UVMap",
        )
        if bake_type == "NORMAL":
            kwargs.update(normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
        bpy.ops.object.bake(**kwargs)
        return _image_to_numpy(bake_img)

    bb_pts = [proxy.matrix_world @ Vector(c) for c in proxy.bound_box]
    proxy_diag = max(
        (
            Vector((max(p.x for p in bb_pts), max(p.y for p in bb_pts), max(p.z for p in bb_pts)))
            - Vector((min(p.x for p in bb_pts), min(p.y for p in bb_pts), min(p.z for p in bb_pts)))
        ).length,
        1.0,
    )
    ao_dist = proxy_diag * 0.14

    # --- CRITICAL: Acquire RTX 4060 OptiX GPU Lock ONLY for Cycles baking! ---
    with OptixGpuLock():
        setup_cycles_optix(scene)
        print(f"[Bake 2K] {asset_name}: 1/7 Albedo...", flush=True)
        _wire_proxy_emit_mode(proxy_mats, mat_meta, "albedo")
        albedo_lin = run_bake("EMIT", samples=1)[:, :, :3]

        print(f"[Bake 2K] {asset_name}: 2/7 Team Color Alpha Mask (team={is_team_colored})...", flush=True)
        _wire_proxy_team_alpha(proxy_mats, team_alpha_map, is_team_colored, img_alpha_cache)
        ta_rgba = run_bake("EMIT", samples=1)
        team_alpha = np.where(ta_rgba[:, :, 3] > 0.5, ta_rgba[:, :, 0], 1.0)

        print(f"[Bake 2K] {asset_name}: 3/7 Curvature/Roughness/Metallic...", flush=True)
        _wire_proxy_emit_mode(proxy_mats, mat_meta, "rm_curv")
        rm_curv = run_bake("EMIT", samples=1)[:, :, :3]
        pointiness = rm_curv[:, :, 0]
        roughness = np.clip(rm_curv[:, :, 1], 0.04, 0.98)
        metallic = np.clip(rm_curv[:, :, 2], 0.0, 1.0)

        print(f"[Bake 2K] {asset_name}: 4/7 Comic Mask (Ink/Hatch/SSS)...", flush=True)
        _wire_proxy_emit_mode(proxy_mats, mat_meta, "mask_ihs")
        ihs = run_bake("EMIT", samples=1)[:, :, :3]
        ink_w = ihs[:, :, 0]
        hatch_w = ihs[:, :, 1]
        sss_w = ihs[:, :, 2]

        print(f"[Bake 2K] {asset_name}: 5/7 Emission...", flush=True)
        _wire_proxy_emit_mode(proxy_mats, mat_meta, "emission")
        emission_lin = run_bake("EMIT", samples=1)[:, :, :3]

        print(f"[Bake 2K] {asset_name}: 6/7 Tangent Normal (+X +Y +Z OpenGL)...", flush=True)
        _wire_proxy_emit_mode(proxy_mats, mat_meta, "bsdf")
        normal_rgb = run_bake("NORMAL", samples=1)[:, :, :3]

        print(f"[Bake 2K] {asset_name}: 7/7 Contact AO (dist={ao_dist:.2f}m, OptiX)...", flush=True)
        if isolated_ao_passes:
            proxy.hide_render = True
            ao_accum = np.ones((resolution, resolution), dtype=np.float32)
            mesh_by_name = {m.name: m for m in meshes}
            for gi, (target_names, occluder_names) in enumerate(isolated_ao_passes):
                t_objs = [mesh_by_name[n] for n in target_names if n in mesh_by_name]
                if not t_objs:
                    continue
                occ_objs = [mesh_by_name[n] for n in occluder_names if n in mesh_by_name and n not in target_names]

                gp = _make_bake_proxy(t_objs, f"__AAA_AO_Tgt_{gi}")
                gp.hide_render = False
                gp_mats = []
                for idx, sl in enumerate(gp.material_slots):
                    if sl.material:
                        cm = sl.material.copy()
                        gp.material_slots[idx].material = cm
                        gp_mats.append(cm)
                _set_bake_target_image(gp_mats, bake_img)
                _wire_proxy_emit_mode(gp_mats, mat_meta, "ao_contact", ao_dist=ao_dist)

                occ_proxy = None
                if occ_objs:
                    occ_proxy = _make_bake_proxy(occ_objs, f"__AAA_AO_Occ_{gi}")
                    occ_proxy.hide_render = False

                ao_rgba = run_bake("EMIT", samples=4, clear=True, obj=gp, margin=10)
                mask = ao_rgba[:, :, 3] > 0.5
                ao_accum = np.where(mask, ao_rgba[:, :, 0], ao_accum)

                # Cleanup temporary AO proxies
                for tmp_o in (gp, occ_proxy):
                    if tmp_o is not None:
                        td = tmp_o.data
                        bpy.data.objects.remove(tmp_o, do_unlink=True)
                        bpy.data.meshes.remove(td)
                for cm in gp_mats:
                    if cm.users == 0:
                        bpy.data.materials.remove(cm)
            ao_raw = np.clip(ao_accum, 0.0, 1.0)
        else:
            _wire_proxy_emit_mode(proxy_mats, mat_meta, "ao_contact", ao_dist=ao_dist)
            ao_rgba = run_bake("EMIT", samples=4)
            ao_raw = np.where(ao_rgba[:, :, 3] > 0.5, ao_rgba[:, :, 0], 1.0)
    # --- GPU LOCK RELEASED! Pure CPU NumPy compositing & PNG save below ---

    # Normalize Tangent Normal cleanly
    nx = normal_rgb[:, :, 0] * 2.0 - 1.0
    ny = normal_rgb[:, :, 1] * 2.0 - 1.0
    nz = np.maximum(normal_rgb[:, :, 2] * 2.0 - 1.0, 0.05)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    normal_clean = np.stack(((nx / nlen) * 0.5 + 0.5, (ny / nlen) * 0.5 + 0.5, (nz / nlen) * 0.5 + 0.5), axis=-1)

    ao = np.clip(0.24 + 0.76 * np.clip(ao_raw, 0.0, 1.0), 0.24, 1.0)

    # Micro-curvature from tangent normal divergence
    dnx = np.roll(nx, -1, axis=1) - np.roll(nx, 1, axis=1)
    dny = np.roll(ny, 1, axis=0) - np.roll(ny, -1, axis=0)
    micro_curv = np.clip(0.5 - 0.35 * (dnx + dny), 0.0, 1.0)
    cavity = np.clip(0.55 * pointiness + 0.25 * micro_curv + 0.20 * ao, 0.0, 1.0)

    crevice_boost = np.clip((0.55 - ao) * 1.4, 0.0, 0.35) + np.clip((0.46 - cavity) * 1.1, 0.0, 0.25)
    ink_final = np.clip(ink_w + crevice_boost, 0.0, 1.0)

    em_lum = 0.299 * emission_lin[:, :, 0] + 0.587 * emission_lin[:, :, 1] + 0.114 * emission_lin[:, :, 2]
    em_suppress = np.clip(1.0 - em_lum * 2.5, 0.0, 1.0)
    hatch_final = np.clip(hatch_w * (0.45 + 0.55 * (1.0 - ao * 0.65)) * em_suppress, 0.0, 1.0)

    albedo_srgb = _linear_to_srgb(albedo_lin)
    lum = (0.299 * albedo_srgb[:, :, 0] + 0.587 * albedo_srgb[:, :, 1] + 0.114 * albedo_srgb[:, :, 2])[:, :, None]
    albedo_srgb = np.clip(lum + (albedo_srgb - lum) * 1.12, 0.0, 1.0)
    albedo_srgb = np.clip(albedo_srgb * (0.88 + 0.22 * cavity[:, :, None]), 0.0, 1.0)

    albedo_rgba = np.ones((resolution, resolution, 4), dtype=np.float32)
    albedo_rgba[:, :, :3] = albedo_srgb
    albedo_rgba[:, :, 3] = np.clip(team_alpha, 0.0, 1.0) if is_team_colored else 1.0

    orm_rgb = np.stack((ao, roughness, metallic), axis=-1)
    comic_rgba = np.stack((cavity, ink_final, hatch_final, np.clip(sss_w, 0.0, 1.0)), axis=-1)
    emission_srgb = _linear_to_srgb(emission_lin)

    _save_numpy_png(albedo_rgba, out_dir / "albedo.png", rgba=True)
    _save_numpy_png(normal_clean, out_dir / "normal.png", rgba=False)
    _save_numpy_png(orm_rgb, out_dir / "orm.png", rgba=False)
    _save_numpy_png(comic_rgba, out_dir / "comic_mask.png", rgba=True)
    _save_numpy_png(emission_srgb, out_dir / "emission.png", rgba=False)

    # Cleanup bake proxy & temp resources
    proxy_data = proxy.data
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.meshes.remove(proxy_data)
    for cm in proxy_mats:
        if cm.users == 0:
            bpy.data.materials.remove(cm)
    bpy.data.images.remove(bake_img)

    for o in bpy.data.objects:
        if o.name in orig_hide_render:
            o.hide_render = orig_hide_render[o.name]

    frac_team = float((albedo_rgba[:, :, 3] < 0.5).mean())
    print(
        f"[Bake 2K] {asset_name} done in {time.perf_counter()-t0:.1f}s -> {out_dir} "
        f"(AO={ao.mean():.3f}, Cav={cavity.mean():.3f}, TeamMask={frac_team:.3f}, EmMax={emission_srgb.max():.3f})",
        flush=True,
    )
    return out_dir


# ===========================================================================
# 5. Reusable Sengoku Sculpting Building Blocks (Biped_hip Local Space!)
#    Note: On Biped_hip (scale=0.45), -Y=Forward, +Y=Back, +X=Left, -X=Right, +Z=Up.
#          1.0 local unit = 0.45 m world.
# ===========================================================================
def add_sashimono_banner(
    sc: SculptAdder,
    arm: bpy.types.Object,
    pole_height: float = 2.6,
    banner_w: float = 0.72,
    banner_h: float = 1.65,
    x_offset: float = 0.0,
    pole_mat: str = "Mat_UnitCedarWood",
    cloth_mat: str = "Mat_TeamBannerCloth",
    trim_mat: str = "Mat_UnitGold",
    parent_bone: str = "prop-back",
) -> list[Vector]:
    """Sculpt a tall Sengoku sashimono war banner pole + billowing cloth flag; returns 4 Spring_* chain points."""
    bh, _ = get_bone_head_tail(arm, parent_bone)
    base = bh + Vector((x_offset, 0.20, -0.35))
    top = base + Vector((0.0, 0.14, pole_height))
    arm_end = top + Vector((0.0, banner_w + 0.06, 0.0))

    # Vertical pole + horizontal crossbar + gilded finial
    sc.add_tube(
        [base, base.lerp(top, 0.5), top],
        [0.048, 0.040, 0.032],
        pole_mat,
        [{parent_bone: 1.0}] * 3,
        sides=8,
    )
    sc.add_tube(
        [top, top.lerp(arm_end, 0.5), arm_end],
        [0.030, 0.028, 0.024],
        pole_mat,
        [{parent_bone: 1.0}] * 3,
        sides=6,
    )
    sc.add_faceted_orb(top + Vector((0.0, 0.0, 0.09)), 0.075, trim_mat, {parent_bone: 1.0}, segs=10, rings=6)

    # Billowing cloth banner hanging down from crossbar (4 control points for Spring_Sashimono_01..03!)
    p0 = top + Vector((0.0, banner_w * 0.52, -0.06))
    p1 = p0 + Vector((0.04, 0.14, -banner_h * 0.34))
    p2 = p0 + Vector((-0.05, 0.28, -banner_h * 0.68))
    p3 = p0 + Vector((0.03, 0.38, -banner_h))
    pts = [p0, p1, p2, p3]
    sc.add_ribbon(
        pts,
        [banner_w, banner_w * 1.02, banner_w * 0.98, banner_w * 0.94],
        0.028,
        [Vector((0.0, 1.0, 0.0))] * 4,
        cloth_mat,
        [{parent_bone: 1.0}] * 4,
        width_segs=5,
        wave_amp=0.045,
    )
    # Gilded horizontal trim bars near top & bottom of cloth
    sc.add_tube(
        [top + Vector((0.0, 0.06, -0.14)), top + Vector((0.0, banner_w, -0.14))],
        [0.022, 0.022],
        trim_mat,
        [{parent_bone: 1.0}] * 2,
        sides=6,
    )
    return pts


def add_flowing_cloak(
    sc: SculptAdder,
    arm: bpy.types.Object,
    width_top: float = 0.86,
    width_bot: float = 1.28,
    length: float = 2.05,
    cloth_mat: str = "Mat_TeamCloakSilk",
    trim_mat: str = "Mat_UnitGold",
    parent_bone: str = "cape1",
) -> list[Vector]:
    """Sculpt a flowing pleated samurai jinbaori cloak/scarf down the back; returns 4 Spring_Cloak_01..03 points."""
    ch, _ = get_bone_head_tail(arm, parent_bone)
    p0 = ch + Vector((0.0, 0.14, 0.08))
    p1 = p0 + Vector((0.0, 0.26, -length * 0.33))
    p2 = p0 + Vector((0.0, 0.44, -length * 0.67))
    p3 = p0 + Vector((0.0, 0.64, -length))
    pts = [p0, p1, p2, p3]
    ws = [{parent_bone: 1.0}, {parent_bone: 1.0}, {parent_bone: 1.0}, {parent_bone: 1.0}]
    sc.add_ribbon(
        pts,
        [width_top, width_top * 1.12, width_bot * 0.96, width_bot],
        0.036,
        [Vector((1.0, 0.0, 0.0))] * 4,
        cloth_mat,
        ws,
        width_segs=6,
        wave_amp=0.055,
    )
    # Collar trim clasp across shoulders
    sc.add_tube(
        [p0 + Vector((-width_top * 0.45, -0.04, 0.02)), p0 + Vector((0.0, 0.06, 0.04)), p0 + Vector((width_top * 0.45, -0.04, 0.02))],
        [0.042, 0.048, 0.042],
        trim_mat,
        [{parent_bone: 1.0}] * 3,
        sides=6,
    )
    return pts


def add_sode_pauldrons(
    sc: SculptAdder,
    arm: bpy.types.Object,
    tiers: int = 3,
    plate_w: float = 0.54,
    plate_h: float = 0.20,
    main_mat: str = "Mat_UnitLacquerBlack",
    accent_mat: str = "Mat_UnitGold",
    lace_mat: str = "Mat_TeamOdoshiLace",
) -> None:
    """Sculpt layered flared Sengoku o-yoroi sode shoulder guards on arm_L and arm_R."""
    for side, abone in ((1.0, "arm_L"), (-1.0, "arm_R")):
        ah, at = get_bone_head_tail(arm, abone)
        for ti in range(tiers):
            frac = 0.05 + ti * 0.28
            ctr = ah + Vector((side * (0.24 + ti * 0.03), 0.02, 0.08 - ti * 0.19))
            mat_n = main_mat if ti % 2 == 0 else lace_mat
            if ti == 0:
                mat_n = accent_mat if tiers >= 4 else main_mat
            sc.add_armor_plate(
                center=ctr,
                normal=Vector((side * 0.90, 0.05, 0.36)),
                tangent=Vector((0.0, 1.0, 0.0)),
                width=plate_w - ti * 0.03,
                height=plate_h,
                thickness=0.038,
                curve=0.08,
                mat_name=mat_n,
                weights={abone: 1.0},
                segs_u=4,
                segs_v=3,
            )
            # Gold rim stud strip on top tier
            if ti == 0:
                sc.add_tube(
                    [ctr + Vector((side * 0.04, -plate_w * 0.42, 0.08)), ctr + Vector((side * 0.04, plate_w * 0.42, 0.08))],
                    [0.026, 0.026],
                    accent_mat,
                    [{abone: 1.0}] * 2,
                    sides=6,
                )


def add_chest_lamellar(
    sc: SculptAdder,
    arm: bpy.types.Object,
    rows: int = 3,
    plate_mat: str = "Mat_UnitLacquerBlack",
    lace_mat: str = "Mat_TeamOdoshiLace",
    trim_mat: str = "Mat_UnitGold",
    add_kusazuri: bool = True,
) -> None:
    """Sculpt curved okegawa-do / o-yoroi breastplate & optional waist kusazuri tasset plates."""
    ch, _ = get_bone_head_tail(arm, "chest")
    for ri in range(rows):
        z_off = 0.38 - ri * 0.22
        m_n = plate_mat if ri % 2 == 0 else lace_mat
        # Front breastplate band
        sc.add_armor_plate(
            center=ch + Vector((0.0, -0.34, z_off)),
            normal=Vector((0.0, -1.0, 0.06)),
            tangent=Vector((1.0, 0.0, 0.0)),
            width=0.78 - ri * 0.04,
            height=0.20,
            thickness=0.042,
            curve=0.14,
            mat_name=m_n,
            weights={"chest": 0.8, "spine1": 0.2},
            segs_u=5,
            segs_v=3,
        )
        # Back plate band
        sc.add_armor_plate(
            center=ch + Vector((0.0, 0.34, z_off)),
            normal=Vector((0.0, 1.0, 0.05)),
            tangent=Vector((1.0, 0.0, 0.0)),
            width=0.74 - ri * 0.04,
            height=0.20,
            thickness=0.040,
            curve=0.12,
            mat_name=m_n,
            weights={"chest": 0.8, "spine1": 0.2},
            segs_u=4,
            segs_v=3,
        )

    # Gilded chest medallion boss
    sc.add_torus_ring(
        ch + Vector((0.0, -0.44, 0.36)),
        Vector((0.0, -1.0, 0.0)),
        major_r=0.11,
        minor_r=0.025,
        mat_name=trim_mat,
        weights={"chest": 1.0},
        major_segs=16,
        minor_segs=6,
    )

    if add_kusazuri:
        hh, _ = get_bone_head_tail(arm, "hip")
        for ang_deg, w_bone in ((0, "hip"), (70, "thigh_L"), (-70, "thigh_R"), (180, "hip")):
            rad = math.radians(ang_deg)
            nx = math.sin(rad)
            ny = -math.cos(rad)
            tang = Vector((math.cos(rad), math.sin(rad), 0.0))
            for ti in range(2):
                sc.add_armor_plate(
                    center=hh + Vector((nx * (0.40 + ti * 0.04), ny * (0.36 + ti * 0.04), -0.18 - ti * 0.24)),
                    normal=Vector((nx, ny, 0.16)),
                    tangent=tang,
                    width=0.46,
                    height=0.22,
                    thickness=0.036,
                    curve=0.07,
                    mat_name=plate_mat if ti == 0 else lace_mat,
                    weights={w_bone: 0.75, "hip": 0.25} if w_bone != "hip" else {"hip": 1.0},
                    segs_u=4,
                    segs_v=2,
                )


def add_kabuto_horns(
    sc: SculptAdder,
    arm: bpy.types.Object,
    span: float = 0.65,
    height: float = 0.78,
    mat_name: str = "Mat_UnitGold",
    parent_bone: str = "prop-helmet",
    add_sun_disk: bool = True,
) -> None:
    """Sculpt dramatic twin gilded kuwagata kabuto horns + central maedate sun crest."""
    hh, _ = get_bone_head_tail(arm, parent_bone)
    brow = hh + Vector((0.0, -0.34, 0.32))
    for side in (-1.0, 1.0):
        pts = [
            brow + Vector((side * 0.06, 0.0, 0.0)),
            brow + Vector((side * span * 0.55, -0.06, height * 0.36)),
            brow + Vector((side * span * 0.95, 0.02, height * 0.78)),
            brow + Vector((side * span * 0.68, 0.08, height * 1.05)),
        ]
        sc.add_tube(
            pts,
            [0.045, 0.062, 0.044, 0.012],
            mat_name,
            [{parent_bone: 1.0}] * 4,
            sides=6,
            flatten=0.32,
        )
    if add_sun_disk:
        sc.add_faceted_orb(brow + Vector((0.0, -0.04, 0.14)), 0.11, mat_name, {parent_bone: 1.0}, segs=12, rings=8)


def add_jingasa_detail(
    sc: SculptAdder,
    arm: bpy.types.Object,
    rim_mat: str = "Mat_UnitIron",
    boss_mat: str = "Mat_UnitGold",
    parent_bone: str = "prop-helmet",
) -> None:
    """Add crisp riveted iron rim, radial armor ribs, and gilded top finial to a jingasa war hat."""
    hh, _ = get_bone_head_tail(arm, parent_bone)
    # Outer brim ring
    sc.add_torus_ring(
        hh + Vector((0.0, 0.0, 0.08)),
        Vector((0.0, 0.0, 1.0)),
        major_r=0.56,
        minor_r=0.036,
        mat_name=rim_mat,
        weights={parent_bone: 1.0},
        major_segs=24,
        minor_segs=6,
    )
    # 6 radial structural ribs + rivets
    apex = hh + Vector((0.0, 0.0, 0.62))
    for k in range(6):
        ang = 2.0 * math.pi * k / 6.0
        rim_p = hh + Vector((math.cos(ang) * 0.55, math.sin(ang) * 0.55, 0.10))
        mid_p = apex.lerp(rim_p, 0.5) + Vector((0.0, 0.0, 0.04))
        sc.add_tube([apex, mid_p, rim_p], [0.025, 0.022, 0.020], rim_mat, [{parent_bone: 1.0}] * 3, sides=5)
    sc.add_faceted_orb(apex + Vector((0.0, 0.0, 0.04)), 0.07, boss_mat, {parent_bone: 1.0}, segs=10, rings=6)


def add_tassel_ribbon(
    sc: SculptAdder,
    anchor: Vector,
    bone_name: str,
    length: float = 0.72,
    width: float = 0.16,
    mat_name: str = "Mat_TeamTasselSilk",
    bead_mat: str = "Mat_UnitGold",
    drift: Vector = Vector((0.0, 0.16, -1.0)),
) -> list[Vector]:
    """Sculpt a silk tassel + gilded knot bead; returns 4 control points for Spring_Tassel_01..03."""
    d = drift.normalized()
    sc.add_faceted_orb(anchor, 0.055, bead_mat, {bone_name: 1.0}, segs=8, rings=6)
    p0 = anchor + d * 0.04
    p1 = anchor + d * (length * 0.35) + Vector((0.02, 0.04, 0.0))
    p2 = anchor + d * (length * 0.70) + Vector((-0.02, 0.08, 0.0))
    p3 = anchor + d * length + Vector((0.01, 0.11, 0.0))
    pts = [p0, p1, p2, p3]
    sc.add_ribbon(
        pts,
        [width * 0.55, width, width * 1.15, width * 0.65],
        0.026,
        [Vector((1.0, 0.0, 0.0))] * 4,
        mat_name,
        [{bone_name: 1.0}] * 4,
        width_segs=3,
        wave_amp=0.02,
    )
    return pts


def add_flowing_sleeve(
    sc: SculptAdder,
    arm: bpy.types.Object,
    side: float,
    bone_name: str,
    mat_name: str = "Mat_UnitWashiWhite",
    trim_mat: str = "Mat_TeamOdoshiLace",
) -> list[Vector]:
    """Sculpt a wide hanging warrior-monk / yamabushi kimono sleeve for Spring_Sleeve_L/R_01..02."""
    fh, ft = get_bone_head_tail(arm, bone_name)
    mid = fh.lerp(ft, 0.45)
    p0 = mid + Vector((side * 0.08, 0.04, -0.05))
    p1 = p0 + Vector((side * 0.14, 0.14, -0.44))
    p2 = p1 + Vector((side * 0.10, 0.20, -0.44))
    pts = [p0, p1, p2]
    sc.add_ribbon(
        pts,
        [0.42, 0.54, 0.48],
        0.036,
        [Vector((0.0, 1.0, 0.0))] * 3,
        mat_name,
        [{bone_name: 1.0}] * 3,
        width_segs=4,
        wave_amp=0.035,
    )
    sc.add_tube(
        [p2 + Vector((0.0, -0.22, 0.02)), p2 + Vector((0.0, 0.22, 0.02))],
        [0.024, 0.024],
        trim_mat,
        [{bone_name: 1.0}] * 2,
        sides=6,
    )
    return pts


def _finish_standard_unit(
    asset_name: str,
    armatures: list[bpy.types.Object],
    meshes: list[bpy.types.Object],
    team_alpha_map: dict[str, float],
    spring_chains_by_arm: list[tuple[bpy.types.Object, list[dict]]],
    min_tris: int,
    max_tris: int,
    disp_strength: float = 0.0040,
    subsurf_overrides: dict[str, int] | None = None,
    is_team_colored: bool = True,
    isolated_ao_passes: list[tuple[list[str], list[str]]] | None = None,
    min_lod3_tris: int = 140,
    asset_scale: float = 0.45,
) -> None:
    """Shared AAA finishing pipeline: UV atlas -> Subsurf+Sculpt -> Spring chains -> 2K GPU Bake -> LOD0..3 -> GLB."""
    out_glb = OUT_GLB_ROOT / "units" / f"{asset_name}.glb"

    preserve_source_uvs_and_wire_materials(meshes)
    convert_tris_to_quads(meshes)
    build_unified_uv_atlas(meshes, angle_deg=76.0, margin=0.0015)
    apply_subsurf_and_sculpt(
        meshes,
        target_min_tris=min_tris,
        target_max_tris=max_tris,
        disp_strength=disp_strength,
        subsurf_levels_override=subsurf_overrides,
    )

    for arm, chains in spring_chains_by_arm:
        if chains:
            inject_spring_chains(arm, meshes, chains)

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=asset_scale)
    tex_dir = bake_unit_textures_2k(
        asset_name,
        meshes,
        mat_meta,
        team_alpha_map,
        resolution=TEX_SIZE,
        is_team_colored=is_team_colored,
        isolated_ao_passes=isolated_ao_passes,
    )

    export_mat = build_aaa_export_material(asset_name, tex_dir, preview_size=512)
    finalize_meshes_and_generate_lods(
        meshes,
        export_mat,
        lod_ratios=(0.42, 0.16, 0.04),
        min_lod3_tris=min_lod3_tris,
    )
    export_unit_glb(armatures, out_glb)


# ===========================================================================
# PART 1: 11 BASE UNITS
# ===========================================================================

# ---------------------------------------------------------------------------
# 1. UNIT_VILLAGER (22k-28k tris, ALL Era1..4_Gear / ricehat / Tool_* / Carry_*,
#    12 NLA clips, ISOLATED AO bake groups!)
# ---------------------------------------------------------------------------
def remaster_unit_villager() -> None:
    asset_name = "unit_villager"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    # Convert every bone-parented prop to skinned mesh on Biped_hip
    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)

    # Rename chin_ricehat_001-mesh.002 -> exact contract name "ricehat"
    body_parts = []
    contract_meshes: dict[str, bpy.types.Object] = {}
    for m in raw_meshes:
        low = m.name.lower()
        if "ricehat" in low:
            m.name = "ricehat"
            m.data.name = "ricehat"
            contract_meshes["ricehat"] = m
        elif m.name in (
            "Era1_Gear", "Era2_Gear", "Era3_Gear", "Era4_Gear",
            "Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife",
            "Carry_Wood", "Carry_Ore", "Carry_Grain",
        ):
            contract_meshes[m.name] = m
        else:
            # Cube.275 (body) + Cube.020 (head)
            body_parts.append(m)

    body_mesh = join_skinned_meshes(body_parts, "Villager_Body", arm)
    meshes = [body_mesh] + [contract_meshes[k] for k in sorted(contract_meshes.keys())]

    # Sculpt AAA detail on Villager_Body (obi sash + flowing sash tassel)
    sc_b = SculptAdder(body_mesh)
    hh, _ = get_bone_head_tail(arm, "hip")
    sc_b.add_torus_ring(
        hh + Vector((0.0, 0.0, 0.14)),
        Vector((0.0, 0.0, 1.0)),
        major_r=0.39,
        minor_r=0.055,
        mat_name="Mat_TeamOdoshiLace",
        weights={"hip": 0.65, "spine": 0.35},
        major_segs=20,
        minor_segs=6,
    )
    tassel_pts = add_tassel_ribbon(
        sc_b,
        hh + Vector((0.36, 0.16, 0.10)),
        "hip",
        length=0.68,
        width=0.14,
        mat_name="Mat_TeamTasselSilk",
        bead_mat="Mat_UnitCedarWood",
        drift=Vector((0.12, 0.20, -1.0)),
    )
    sc_b.commit()

    # Sculpt woven bamboo ribs & rim on ricehat
    if "ricehat" in contract_meshes:
        sc_h = SculptAdder(contract_meshes["ricehat"])
        hel_h, _ = get_bone_head_tail(arm, "prop-helmet")
        sc_h.add_torus_ring(
            hel_h + Vector((0.0, 0.0, 0.06)),
            Vector((0.0, 0.0, 1.0)),
            major_r=0.58,
            minor_r=0.032,
            mat_name="Mat_UnitBamboo",
            weights={"prop-helmet": 1.0},
            major_segs=24,
            minor_segs=6,
        )
        apex = hel_h + Vector((0.0, 0.0, 0.56))
        for k in range(6):
            ang = 2.0 * math.pi * k / 6.0
            rim_p = hel_h + Vector((math.cos(ang) * 0.56, math.sin(ang) * 0.56, 0.08))
            sc_h.add_tube([apex, apex.lerp(rim_p, 0.5) + Vector((0, 0, 0.03)), rim_p], [0.022, 0.018, 0.016], "Mat_UnitStraw", [{"prop-helmet": 1.0}] * 3, sides=5)
        sc_h.commit()

    # Sculpt subtle Era-specific detailing directly onto Era1..4_Gear so each era pops in 4K!
    ch, _ = get_bone_head_tail(arm, "chest")
    if "Era1_Gear" in contract_meshes:
        sc1 = SculptAdder(contract_meshes["Era1_Gear"])
        sc1.add_torus_ring(ch + Vector((0.0, 0.02, 0.52)), Vector((0.0, 0.0, 1.0)), 0.34, 0.045, "Mat_UnitStraw", {"chest": 1.0}, major_segs=18, minor_segs=6, wave_amp=0.015, wave_freq=8)
        sc1.commit()
    if "Era2_Gear" in contract_meshes:
        sc2 = SculptAdder(contract_meshes["Era2_Gear"])
        sc2.add_torus_ring(ch + Vector((0.0, 0.02, 0.48)), Vector((0.0, 0.0, 1.0)), 0.38, 0.042, "Mat_UnitLacquerScarlet", {"chest": 1.0}, major_segs=18, minor_segs=6)
        sc2.commit()
    if "Era3_Gear" in contract_meshes:
        sc3 = SculptAdder(contract_meshes["Era3_Gear"])
        add_sode_pauldrons(sc3, arm, tiers=2, plate_w=0.38, plate_h=0.14, main_mat="Mat_UnitLacquerBlack", accent_mat="Mat_UnitGold", lace_mat="Mat_TeamOdoshiLace")
        sc3.commit()
    if "Era4_Gear" in contract_meshes:
        sc4 = SculptAdder(contract_meshes["Era4_Gear"])
        add_sode_pauldrons(sc4, arm, tiers=2, plate_w=0.42, plate_h=0.16, main_mat="Mat_UnitGold", accent_mat="Mat_UnitLacquerScarlet", lace_mat="Mat_UnitLacquerBlack")
        sc4.commit()

    # Subtle steel/wood bevel reinforcement on tools
    for tname, pbone, mat_n in (
        ("Tool_Axe", "prop-weapon_L", "Mat_UnitSteel"),
        ("Tool_Pick", "prop-weapon_R", "Mat_UnitSteel"),
        ("Tool_Hammer", "prop-weapon_R", "Mat_UnitIron"),
        ("Tool_Hoe", "prop-weapon_R", "Mat_UnitSteel"),
        ("Tool_Knife", "prop-weapon_R", "Mat_UnitSteel"),
    ):
        if tname in contract_meshes:
            sct = SculptAdder(contract_meshes[tname])
            wh, _ = get_bone_head_tail(arm, pbone)
            sct.add_torus_ring(wh, Vector((0.0, 1.0, 0.0)), 0.06, 0.022, "Mat_UnitBrass", {pbone: 1.0}, major_segs=12, minor_segs=6)
            sct.commit()

    # Subsurf overrides carefully tuned across all 14 meshes to land cleanly inside 22k..28k tris!
    sub_ov = {
        "Villager_Body": 1,
        "Era1_Gear": 1,
        "Era2_Gear": 1,
        "Era3_Gear": 1,
        "Era4_Gear": 1,
        "ricehat": 1,
        "Tool_Axe": 1,
        "Tool_Pick": 1,
        "Tool_Hammer": 1,
        "Tool_Hoe": 1,
        "Tool_Knife": 1,
        "Carry_Wood": 1,
        "Carry_Ore": 1,
        "Carry_Grain": 1,
    }

    # ISOLATED AO BAKE GROUPS: mutually exclusive Era gear, Tools, and Carry crates NEVER shadow the body or each other!
    isolated_ao = [
        (["Villager_Body"], []),
        (["Era1_Gear"], ["Villager_Body"]),
        (["Era2_Gear", "ricehat"], ["Villager_Body"]),
        (["Era3_Gear"], ["Villager_Body"]),
        (["Era4_Gear"], ["Villager_Body"]),
        (["Tool_Axe", "Carry_Grain"], ["Villager_Body"]),
        (["Tool_Pick"], ["Villager_Body"]),
        (["Tool_Hammer"], ["Villager_Body"]),
        (["Tool_Hoe"], ["Villager_Body"]),
        (["Tool_Knife"], ["Villager_Body"]),
        (["Carry_Wood"], ["Villager_Body"]),
        (["Carry_Ore"], ["Villager_Body"]),
    ]

    spring_chains = [
        {
            "prefix": "Spring_Tassel",
            "parent": "hip",
            "points": tassel_pts[:3],  # _01.._02
            "radius": 0.42,
            "blend": 0.78,
            "target_meshes": ["Villager_Body"],
            "mat_keywords": ["tassel"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=meshes,
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=22500,
        max_tris=27500,
        disp_strength=0.0032,
        subsurf_overrides=sub_ov,
        is_team_colored=True,
        isolated_ao_passes=isolated_ao,
        min_lod3_tris=36,
    )


# ---------------------------------------------------------------------------
# 2. UNIT_ASHIGARU (18k-24k tris, okegawa-do, riveted jingasa, yari + tassel, sashimono)
# ---------------------------------------------------------------------------
def remaster_unit_ashigaru() -> None:
    asset_name = "unit_ashigaru"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Ashigaru_Mesh", arm)

    sc = SculptAdder(mesh)
    add_chest_lamellar(sc, arm, rows=3, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_TeamOdoshiLace", trim_mat="Mat_UnitIron", add_kusazuri=True)
    add_sode_pauldrons(sc, arm, tiers=2, plate_w=0.44, plate_h=0.16, main_mat="Mat_UnitLacquerBlack", accent_mat="Mat_UnitIron", lace_mat="Mat_TeamOdoshiLace")
    add_jingasa_detail(sc, arm, rim_mat="Mat_UnitIron", boss_mat="Mat_UnitGold")

    # Elongated yari spear shaft + steel spearhead + cross-collar + flowing spear tassel
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    spear_tip = wr_h + Vector((0.0, -4.15, 0.06))
    spear_collar = wr_h + Vector((0.0, -3.35, 0.04))
    spear_butt = wr_h + Vector((0.0, 2.05, -0.02))
    sc.add_tube([spear_butt, wr_h, spear_collar], [0.042, 0.045, 0.044], "Mat_UnitCedarWood", [{"prop-weapon_R": 1.0}] * 3, sides=8)
    sc.add_torus_ring(spear_collar, Vector((0.0, -1.0, 0.0)), 0.065, 0.025, "Mat_UnitBrass", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=6)
    sc.add_tube(
        [spear_collar, spear_collar.lerp(spear_tip, 0.35), spear_collar.lerp(spear_tip, 0.72), spear_tip],
        [0.058, 0.088, 0.052, 0.008],
        "Mat_UnitSteel",
        [{"prop-weapon_R": 1.0}] * 4,
        sides=6,
        flatten=0.34,
    )
    tassel_pts = add_tassel_ribbon(
        sc,
        spear_collar + Vector((0.0, 0.06, -0.05)),
        "prop-weapon_R",
        length=0.68,
        width=0.16,
        mat_name="Mat_TeamTasselSilk",
        bead_mat="Mat_UnitBrass",
        drift=Vector((0.0, 0.14, -1.0)),
    )

    # Tall back sashimono war banner
    sash_pts = add_sashimono_banner(sc, arm, pole_height=2.45, banner_w=0.68, banner_h=1.55)
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Sashimono",
            "parent": "prop-back",
            "points": sash_pts,
            "radius": 0.65,
            "blend": 0.82,
            "mat_keywords": ["teambanner"],
        },
        {
            "prefix": "Spring_Tassel",
            "parent": "prop-weapon_R",
            "points": tassel_pts,
            "radius": 0.45,
            "blend": 0.80,
            "mat_keywords": ["teamtassel"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=18500,
        max_tris=23500,
        subsurf_overrides={"Ashigaru_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 3. UNIT_SAMURAI (22k-30k tris, o-yoroi lamellar, horned kabuto, katana+wakizashi,
#    Spring_Sashimono_01..03, Spring_Cloak_01..03)
# ---------------------------------------------------------------------------
def remaster_unit_samurai() -> None:
    asset_name = "unit_samurai"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Samurai_Mesh", arm)

    sc = SculptAdder(mesh)
    add_chest_lamellar(sc, arm, rows=4, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_TeamOdoshiLace", trim_mat="Mat_UnitGold", add_kusazuri=True)
    add_sode_pauldrons(sc, arm, tiers=3, plate_w=0.56, plate_h=0.20, main_mat="Mat_UnitLacquerBlack", accent_mat="Mat_UnitGold", lace_mat="Mat_TeamOdoshiLace")
    add_kabuto_horns(sc, arm, span=0.68, height=0.76, mat_name="Mat_UnitGold", add_sun_disk=True)

    # Refined curved katana blade + gilded tsuba handguard on prop-weapon_R
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    sc.add_torus_ring(wr_h + Vector((0.0, -0.18, 0.02)), Vector((0.0, -1.0, 0.0)), 0.11, 0.028, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=16, minor_segs=6)
    k_pts = [
        wr_h + Vector((0.0, -0.20, 0.02)),
        wr_h + Vector((0.0, -0.95, 0.05)),
        wr_h + Vector((0.0, -1.72, 0.12)),
        wr_h + Vector((0.0, -2.30, 0.22)),
    ]
    sc.add_tube(k_pts, [0.055, 0.052, 0.044, 0.008], "Mat_UnitSteel", [{"prop-weapon_R": 1.0}] * 4, sides=6, flatten=0.25)

    # Companion wakizashi scabbard at left hip (prop-sheath_L)
    sh_h, _ = get_bone_head_tail(arm, "prop-sheath_L")
    wak_pts = [
        sh_h + Vector((0.08, -0.35, 0.12)),
        sh_h + Vector((0.12, 0.18, 0.02)),
        sh_h + Vector((0.14, 0.72, -0.12)),
    ]
    sc.add_tube(wak_pts, [0.044, 0.042, 0.036], "Mat_UnitLacquerBlack", [{"prop-sheath_L": 1.0}] * 3, sides=8, flatten=0.55)
    sc.add_torus_ring(wak_pts[0] + Vector((0.0, -0.04, 0.0)), Vector((0.0, -1.0, 0.0)), 0.075, 0.020, "Mat_UnitGold", {"prop-sheath_L": 1.0}, major_segs=12, minor_segs=6)

    # Flowing jinbaori cloak + back sashimono banner
    cloak_pts = add_flowing_cloak(sc, arm, width_top=0.82, width_bot=1.18, length=1.85, cloth_mat="Mat_TeamCloakSilk", trim_mat="Mat_UnitGold")
    sash_pts = add_sashimono_banner(sc, arm, pole_height=2.65, banner_w=0.72, banner_h=1.65)
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Sashimono",
            "parent": "prop-back",
            "points": sash_pts,
            "radius": 0.68,
            "blend": 0.82,
            "mat_keywords": ["teambanner"],
        },
        {
            "prefix": "Spring_Cloak",
            "parent": "cape1",
            "points": cloak_pts,
            "radius": 0.72,
            "blend": 0.78,
            "mat_keywords": ["teamcloak"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=22500,
        max_tris=29500,
        subsurf_overrides={"Samurai_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 4. UNIT_YUMI (18k-24k tris, asymmetric tall yumi bow, feathered quiver, laced armor, Spring_Tassel)
# ---------------------------------------------------------------------------
def remaster_unit_yumi() -> None:
    asset_name = "unit_yumi"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Yumi_Mesh", arm)

    sc = SculptAdder(mesh)
    add_chest_lamellar(sc, arm, rows=3, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_TeamOdoshiLace", trim_mat="Mat_UnitBrass", add_kusazuri=True)
    add_sode_pauldrons(sc, arm, tiers=2, plate_w=0.42, plate_h=0.16, main_mat="Mat_UnitLacquerBlack", accent_mat="Mat_UnitBrass", lace_mat="Mat_TeamOdoshiLace")

    # Iconic ASYMMETRIC tall Japanese YUMI bow bound cleanly to prop-weapon_bow!
    # Grip sits at lower 1/3; upper limb rises ~2.35 local units, lower limb descends ~1.15 local units!
    bow_bone = find_bone_ci(arm, ["prop-weapon_bow", "prop-weapon_L", "hand_L"]) or "hand_L"
    bh, _ = get_bone_head_tail(arm, bow_bone)
    yumi_pts = [
        bh + Vector((0.0, 0.34, -1.18)),   # recurved lower tip (hazu)
        bh + Vector((0.0, -0.05, -0.78)),  # lower belly
        bh + Vector((0.0, -0.14, -0.26)),  # lower grip approach
        bh + Vector((0.0, -0.12, 0.04)),   # rattan grip (nigiri)
        bh + Vector((0.0, -0.16, 0.72)),   # upper belly
        bh + Vector((0.0, -0.04, 1.56)),   # upper curve
        bh + Vector((0.0, 0.36, 2.32)),    # recurved tall upper tip (ur弭)
    ]
    yumi_rads = [0.022, 0.038, 0.046, 0.052, 0.045, 0.036, 0.020]
    sc.add_tube(yumi_pts, yumi_rads, "Mat_UnitLacquerScarlet", [{bow_bone: 1.0}] * len(yumi_pts), sides=8, flatten=0.62)
    # Rattan grip wrapping bands
    for gz in (-0.10, 0.0, 0.10, 0.20):
        sc.add_torus_ring(bh + Vector((0.0, -0.12, gz)), Vector((0.0, 0.0, 1.0)), 0.056, 0.014, "Mat_UnitBamboo", {bow_bone: 1.0}, major_segs=10, minor_segs=5)
    # Taut hemp bowstring connecting upper & lower tips
    sc.add_tube([yumi_pts[0], yumi_pts[0].lerp(yumi_pts[-1], 0.5), yumi_pts[-1]], [0.010, 0.010, 0.010], "Mat_UnitWashiWhite", [{bow_bone: 1.0}] * 3, sides=5)

    # Sculpted feathered arrow fletchings protruding from left hip quiver (prop-sheath_L)
    qh, _ = get_bone_head_tail(arm, "prop-sheath_L")
    for ai in range(6):
        ang = ai * math.pi / 3.0
        a_base = qh + Vector((0.10 + math.cos(ang) * 0.11, 0.18 + math.sin(ang) * 0.11, 0.32))
        a_tip = a_base + Vector((math.cos(ang) * 0.04, 0.16, 0.52))
        sc.add_tube([a_base, a_tip], [0.016, 0.014], "Mat_UnitBamboo", [{"prop-sheath_L": 1.0}] * 2, sides=5)
        # Feathered fletching vane
        f_mid = a_base.lerp(a_tip, 0.80)
        sc.add_ribbon(
            [f_mid, a_tip],
            [0.085, 0.065],
            0.012,
            [Vector((math.cos(ang + 0.5), math.sin(ang + 0.5), 0.0))] * 2,
            "Mat_UnitWashiWhite" if ai % 2 == 0 else "Mat_UnitLacquerScarlet",
            [{"prop-sheath_L": 1.0}] * 2,
            width_segs=2,
        )

    # Quiver silk tassel driven by Spring_Tassel_01..03
    tassel_pts = add_tassel_ribbon(
        sc,
        qh + Vector((0.24, 0.34, 0.12)),
        "prop-sheath_L",
        length=0.72,
        width=0.16,
        mat_name="Mat_TeamTasselSilk",
        bead_mat="Mat_UnitGold",
        drift=Vector((0.12, 0.22, -1.0)),
    )
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tassel",
            "parent": "prop-sheath_L",
            "points": tassel_pts,
            "radius": 0.48,
            "blend": 0.82,
            "mat_keywords": ["teamtassel"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=18500,
        max_tris=23500,
        subsurf_overrides={"Yumi_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 5. UNIT_CAVALRY (26k-34k tris, DUAL-SKIN Horse + Rider, merged NLA clips,
#    horse armor barding, Spring_Tail_01..03, horned kabuto, Spring_Sashimono_01..03)
# ---------------------------------------------------------------------------
def _remaster_cavalry_shared(
    asset_name: str,
    is_akazonae: bool,
    min_tris: int,
    max_tris: int,
) -> None:
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / "unit_cavalry.glb")
    ta = init_shared_unit_materials()

    rider_arm = next(a for a in armatures if "biped" in a.name.lower())
    horse_arm = next(a for a in armatures if "horse" in a.name.lower())

    if is_akazonae:
        # Replace rider's basic maedate & sword with Takeda Shingen's legendary yak-mane horned kabuto & flaming lance!
        raw_meshes = remove_mesh_objs(raw_meshes, ["Cav_Maedate", "curved_dao"])

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)

    rider_parts = [m for m in raw_meshes if m.parent == rider_arm]
    horse_parts = [m for m in raw_meshes if m.parent == horse_arm]

    rider_mesh = join_skinned_meshes(rider_parts, "Akazonae_Rider" if is_akazonae else "Cavalry_Rider", rider_arm)
    horse_mesh = join_skinned_meshes(horse_parts, "Akazonae_Horse" if is_akazonae else "Cavalry_Horse", horse_arm)
    meshes = [horse_mesh, rider_mesh]

    # --- A. Sculpt Warhorse Armor Barding, Chanfron, Mane & Flowing Tail ---
    sch = SculptAdder(horse_mesh)
    h_head, _ = get_bone_head_tail(horse_arm, "Horse_Head")
    h_neck2, _ = get_bone_head_tail(horse_arm, "Horse_Neck_2")
    h_neck1, _ = get_bone_head_tail(horse_arm, "Horse_Neck_1")
    h_sp1, _ = get_bone_head_tail(horse_arm, "Horse_Spine_1")
    h_sp2, _ = get_bone_head_tail(horse_arm, "Horse_Spine_2")
    h_tail_b, _ = get_bone_head_tail(horse_arm, "Horse_Tail_base")

    barding_mat = "Mat_UnitLacquerCrimson" if is_akazonae else "Mat_UnitLacquerBlack"
    trim_mat = "Mat_UnitGold"
    lace_mat = "Mat_UnitLacquerScarlet" if is_akazonae else "Mat_TeamOdoshiLace"

    # Warhorse chest peytral & flank lamellar barding plates
    for side in (-1.0, 1.0):
        for bi in range(4):
            y_pos = h_sp2.y - 0.55 + bi * 0.62
            sch.add_armor_plate(
                center=Vector((side * 0.86, y_pos, h_sp1.z - 0.18)),
                normal=Vector((side * 0.95, 0.0, 0.18)),
                tangent=Vector((0.0, 1.0, 0.0)),
                width=0.68,
                height=0.58 if is_akazonae else 0.44,
                thickness=0.055,
                curve=0.14,
                mat_name=barding_mat if bi % 2 == 0 else lace_mat,
                weights={"Horse_Spine_1": 0.6, "Horse_Spine_2": 0.4} if bi < 2 else {"Horse_Spine_1": 0.7, "Horse_Spine": 0.3},
                segs_u=4,
                segs_v=4,
            )
    # Front chest peytral breastplate
    sch.add_armor_plate(
        center=h_sp2 + Vector((0.0, -1.12, -0.22)),
        normal=Vector((0.0, -1.0, 0.10)),
        tangent=Vector((1.0, 0.0, 0.0)),
        width=1.45,
        height=0.65,
        thickness=0.060,
        curve=0.34,
        mat_name=barding_mat,
        weights={"Horse_Spine_2": 1.0},
        segs_u=6,
        segs_v=4,
    )
    # Gilded chest medallion boss on warhorse
    sch.add_torus_ring(
        h_sp2 + Vector((0.0, -1.36, -0.20)),
        Vector((0.0, -1.0, 0.0)),
        major_r=0.22,
        minor_r=0.045,
        mat_name=trim_mat,
        weights={"Horse_Spine_2": 1.0},
        major_segs=18,
        minor_segs=6,
    )

    # Warhorse Chanfron face armor plate (+ gilded bull horns on Takeda Akazonae!)
    sch.add_armor_plate(
        center=h_head + Vector((0.0, -0.58, -0.18)),
        normal=Vector((0.0, -0.78, 0.62)),
        tangent=Vector((1.0, 0.0, 0.0)),
        width=0.54 if is_akazonae else 0.42,
        height=0.95 if is_akazonae else 0.74,
        thickness=0.050,
        curve=0.14,
        mat_name=barding_mat,
        weights={"Horse_Head": 1.0},
        segs_u=4,
        segs_v=5,
    )
    sch.add_faceted_orb(h_head + Vector((0.0, -0.52, 0.14)), 0.12, trim_mat, {"Horse_Head": 1.0}, segs=12, rings=8)
    if is_akazonae:
        # Sweeping golden chanfron dragon horns on the Akazonae warhorse!
        for side in (-1.0, 1.0):
            sch.add_tube(
                [
                    h_head + Vector((side * 0.14, -0.36, 0.24)),
                    h_head + Vector((side * 0.42, -0.52, 0.62)),
                    h_head + Vector((side * 0.56, -0.34, 1.04)),
                ],
                [0.068, 0.048, 0.014],
                trim_mat,
                [{"Horse_Head": 1.0}] * 3,
                sides=8,
            )

    # Flowing sculpted mane locks along neck
    for mi in range(5):
        frac = mi / 4.0
        mp = h_neck1.lerp(h_neck2, frac) + Vector((0.0, 0.28, 0.42 + frac * 0.18))
        sch.add_ribbon(
            [mp, mp + Vector((0.18, 0.26, -0.18)), mp + Vector((0.28, 0.42, -0.46))],
            [0.24, 0.28, 0.12],
            0.045,
            [Vector((0.0, 1.0, 0.0))] * 3,
            "Mat_UnitYakMane" if is_akazonae else "Mat_UnitHorseHair",
            [{"Horse_Neck_1": 1.0 - frac, "Horse_Neck_2": frac}] * 3,
            width_segs=3,
            wave_amp=0.03,
        )

    # Full sweeping multi-strand horse tail driven by Spring_Tail_01..03!
    tail_p0 = h_tail_b + Vector((0.0, 0.26, 0.02))
    tail_p1 = tail_p0 + Vector((0.0, 0.56, -0.68))
    tail_p2 = tail_p1 + Vector((0.0, 0.42, -0.82))
    tail_p3 = tail_p2 + Vector((0.0, 0.28, -0.86))
    tail_pts = [tail_p0, tail_p1, tail_p2, tail_p3]
    tail_mat = "Mat_UnitHorseHair"
    for x_off, w_sc in ((0.0, 1.0), (0.14, 0.65), (-0.14, 0.65)):
        t_c = [p + Vector((x_off, abs(x_off) * 0.3, 0.0)) for p in tail_pts]
        sch.add_ribbon(
            t_c,
            [0.26 * w_sc, 0.38 * w_sc, 0.34 * w_sc, 0.14 * w_sc],
            0.055,
            [Vector((1.0, 0.0, 0.0))] * 4,
            tail_mat,
            [{"Horse_Tail_base": 1.0}] * 4,
            width_segs=4,
            wave_amp=0.045,
        )
    sch.commit()

    # --- B. Sculpt Cavalry / Takeda Akazonae Rider Armor, Kabuto, Weapon & Sashimono ---
    scr = SculptAdder(rider_mesh)
    add_chest_lamellar(
        scr,
        rider_arm,
        rows=4 if is_akazonae else 3,
        plate_mat=barding_mat,
        lace_mat=lace_mat,
        trim_mat=trim_mat,
        add_kusazuri=True,
    )
    add_sode_pauldrons(
        scr,
        rider_arm,
        tiers=4 if is_akazonae else 3,
        plate_w=0.62 if is_akazonae else 0.54,
        plate_h=0.20,
        main_mat=barding_mat,
        accent_mat=trim_mat,
        lace_mat=lace_mat,
    )

    if is_akazonae:
        # Monumental Takeda Shingen Golden-Horned White-Yak-Mane Kabuto!
        add_kabuto_horns(scr, rider_arm, span=0.92, height=1.08, mat_name="Mat_UnitGold", add_sun_disk=True)
        hh, _ = get_bone_head_tail(rider_arm, "prop-helmet")
        # Dense radial cascade of white yak-hair mane locks surrounding the kabuto!
        for k in range(14):
            ang = 2.0 * math.pi * k / 14.0
            # Keep front face clear (-Y)
            if math.sin(ang) < -0.55 and abs(math.cos(ang)) < 0.65:
                continue
            rad_v = Vector((math.cos(ang), math.sin(ang), 0.0))
            m0 = hh + rad_v * 0.24 + Vector((0.0, 0.0, 0.56))
            m1 = hh + rad_v * 0.58 + Vector((0.0, 0.0, 0.36))
            m2 = hh + rad_v * 0.72 + Vector((0.0, 0.0, -0.04))
            m3 = hh + rad_v * 0.66 + Vector((0.0, 0.0, -0.44))
            scr.add_tube(
                [m0, m1, m2, m3],
                [0.095, 0.115, 0.088, 0.025],
                "Mat_UnitYakMane",
                [{"prop-helmet": 1.0}] * 4,
                sides=6,
                ridge_amp=0.16,
                ridge_freq=4.0,
            )

        # Flaming Cavalry Lance (Yari) with blazing crimson-gold pennant on prop-weapon_R!
        wr_h, _ = get_bone_head_tail(rider_arm, "prop-weapon_R")
        l_butt = wr_h + Vector((0.0, 2.35, -0.10))
        l_col = wr_h + Vector((0.0, -3.45, 0.16))
        l_tip = wr_h + Vector((0.0, -4.45, 0.20))
        scr.add_tube([l_butt, wr_h, l_col], [0.048, 0.052, 0.048], "Mat_UnitLacquerCrimson", [{"prop-weapon_R": 1.0}] * 3, sides=8)
        scr.add_torus_ring(l_col, Vector((0.0, -1.0, 0.0)), 0.085, 0.030, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=6)
        scr.add_tube([l_col, l_col.lerp(l_tip, 0.35), l_tip], [0.068, 0.115, 0.010], "Mat_UnitSteel", [{"prop-weapon_R": 1.0}] * 3, sides=6, flatten=0.30)
        # Flaming lance pennant ribbon
        scr.add_ribbon(
            [
                l_col + Vector((0.0, 0.10, -0.04)),
                l_col + Vector((0.06, 0.55, -0.26)),
                l_col + Vector((-0.05, 1.05, -0.42)),
                l_col + Vector((0.04, 1.50, -0.34)),
            ],
            [0.24, 0.34, 0.22, 0.04],
            0.028,
            [Vector((0.0, 0.0, 1.0))] * 4,
            "Mat_UnitLacquerScarlet",
            [{"prop-weapon_R": 1.0}] * 4,
            width_segs=3,
            wave_amp=0.04,
        )
        # Blazing crimson-gold Furinkazan back banner (tall & heroic!)
        sash_pts = add_sashimono_banner(
            scr,
            rider_arm,
            pole_height=3.20,
            banner_w=0.88,
            banner_h=2.05,
            pole_mat="Mat_UnitLacquerCrimson",
            cloth_mat="Mat_TeamBannerCloth",
            trim_mat="Mat_UnitGold",
        )
    else:
        add_kabuto_horns(scr, rider_arm, span=0.66, height=0.72, mat_name="Mat_UnitGold", add_sun_disk=True)
        # Cavalry curved tachi blade refinement
        wr_h, _ = get_bone_head_tail(rider_arm, "prop-weapon_R")
        scr.add_torus_ring(wr_h + Vector((0.0, -0.18, 0.02)), Vector((0.0, -1.0, 0.0)), 0.10, 0.026, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=6)
        scr.add_tube(
            [wr_h + Vector((0, -0.20, 0.02)), wr_h + Vector((0, -1.25, 0.08)), wr_h + Vector((0, -2.35, 0.22))],
            [0.052, 0.046, 0.008],
            "Mat_UnitSteel",
            [{"prop-weapon_R": 1.0}] * 3,
            sides=6,
            flatten=0.26,
        )
        sash_pts = add_sashimono_banner(scr, rider_arm, pole_height=2.65, banner_w=0.74, banner_h=1.68)

    scr.commit()

    horse_springs = [
        {
            "prefix": "Spring_Tail",
            "parent": "Horse_Tail_base",
            "points": tail_pts,
            "radius": 0.95,
            "blend": 0.80,
            "target_meshes": [horse_mesh.name],
            "mat_keywords": ["horsehair", "horseprop_1"],
        }
    ]
    rider_springs = [
        {
            "prefix": "Spring_Sashimono",
            "parent": "prop-back",
            "points": sash_pts,
            "radius": 0.78,
            "blend": 0.82,
            "target_meshes": [rider_mesh.name],
            "mat_keywords": ["teambanner", "sashimono"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=meshes,
        team_alpha_map=ta,
        spring_chains_by_arm=[(horse_arm, horse_springs), (rider_arm, rider_springs)],
        min_tris=min_tris,
        max_tris=max_tris,
        disp_strength=0.0036,
        subsurf_overrides={horse_mesh.name: 1, rider_mesh.name: 1},
        min_lod3_tris=120,
    )


def remaster_unit_cavalry() -> None:
    _remaster_cavalry_shared("unit_cavalry", is_akazonae=False, min_tris=26500, max_tris=33500)


# ---------------------------------------------------------------------------
# 6. UNIT_SHINOBI (18k-25k tris, midnight wraps, scarf Spring_Cloak_01..03,
#    headband Spring_Hair_01..02, shurikens & kunai belt)
# ---------------------------------------------------------------------------
def remaster_unit_shinobi() -> None:
    asset_name = "unit_shinobi"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Shinobi_Mesh", arm)

    sc = SculptAdder(mesh)
    # Midnight shinobi forearm bracers & shin guards
    for side, fbone, lbone in ((1.0, "forearm_L", "leg_L"), (-1.0, "forearm_R", "leg_R")):
        fh, ft = get_bone_head_tail(arm, fbone)
        sc.add_tube([fh.lerp(ft, 0.2), fh.lerp(ft, 0.85)], [0.16, 0.13], "Mat_UnitLacquerBlack", [{fbone: 1.0}] * 2, sides=8, ridge_amp=0.10, ridge_freq=4.0)
        lh, lt = get_bone_head_tail(arm, lbone)
        sc.add_tube([lh.lerp(lt, 0.15), lh.lerp(lt, 0.82)], [0.19, 0.15], "Mat_UnitMidnightCloth", [{lbone: 1.0}] * 2, sides=8, ridge_amp=0.08, ridge_freq=5.0)

    # Belt with holstered steel shurikens & kunai throwing knives!
    hh, _ = get_bone_head_tail(arm, "hip")
    sc.add_torus_ring(hh + Vector((0.0, 0.0, 0.16)), Vector((0.0, 0.0, 1.0)), 0.41, 0.052, "Mat_UnitLeather", {"hip": 1.0}, major_segs=20, minor_segs=6)
    # 2 sculpted 4-pointed steel shurikens on right hip
    for si in range(2):
        sh_c = hh + Vector((-0.44, -0.08 + si * 0.22, 0.14))
        for k in range(4):
            ang = k * math.pi * 0.5 + 0.35
            tip = sh_c + Vector((-0.03, math.cos(ang) * 0.17, math.sin(ang) * 0.17))
            sc.add_tube([sh_c, tip], [0.036, 0.006], "Mat_UnitSteel", [{"hip": 1.0}] * 2, sides=4, flatten=0.35)
    # 3 sculpted kunai holstered on left hip
    for ki in range(3):
        k_top = hh + Vector((0.43, -0.14 + ki * 0.14, 0.26))
        k_bot = k_top + Vector((0.04, 0.02, -0.42))
        sc.add_tube([k_top, k_top.lerp(k_bot, 0.45), k_bot], [0.022, 0.046, 0.006], "Mat_UnitSteel", [{"hip": 1.0}] * 3, sides=4, flatten=0.40)
        sc.add_torus_ring(k_top + Vector((0.0, 0.0, 0.04)), Vector((1.0, 0.0, 0.0)), 0.035, 0.010, "Mat_UnitIron", {"hip": 1.0}, major_segs=10, minor_segs=4)

    # Billowing shinobi scarf trailing from collar (Spring_Cloak_01..03)
    c1h, _ = get_bone_head_tail(arm, "cape1")
    scarf_pts = [
        c1h + Vector((0.0, 0.16, 0.16)),
        c1h + Vector((0.06, 0.48, -0.26)),
        c1h + Vector((-0.06, 0.86, -0.78)),
        c1h + Vector((0.04, 1.24, -1.32)),
    ]
    sc.add_ribbon(scarf_pts, [0.46, 0.52, 0.44, 0.24], 0.030, [Vector((1.0, 0.0, 0.0))] * 4, "Mat_TeamScarf", [{"cape1": 1.0}] * 4, width_segs=4, wave_amp=0.04)

    # Twin fluttering headband tails (Spring_Hair_01..02)
    hd_h, _ = get_bone_head_tail(arm, "head")
    hb_pts = [
        hd_h + Vector((0.0, 0.28, 0.26)),
        hd_h + Vector((0.04, 0.62, 0.16)),
        hd_h + Vector((-0.04, 0.96, -0.02)),
    ]
    for side in (-1.0, 1.0):
        pts_s = [p + Vector((side * (0.06 + i * 0.05), 0.0, -i * 0.04)) for i, p in enumerate(hb_pts)]
        sc.add_ribbon(pts_s, [0.11, 0.10, 0.05], 0.018, [Vector((1.0, 0.0, 0.0))] * 3, "Mat_TeamScarf", [{"head": 1.0}] * 3, width_segs=3, wave_amp=0.02)

    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Cloak",
            "parent": "cape1",
            "points": scarf_pts,
            "radius": 0.65,
            "blend": 0.84,
            "mat_keywords": ["teamscarf", "scarf"],
        },
        {
            "prefix": "Spring_Hair",
            "parent": "head",
            "points": hb_pts,
            "radius": 0.48,
            "blend": 0.82,
            "mat_keywords": ["teamscarf"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=18500,
        max_tris=24500,
        subsurf_overrides={"Shinobi_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 7. UNIT_SOHEI (20k-28k tris, white head-cowl, o-yoroi over monk robes, curved naginata,
#    ofuda prayer talismans, bead rosary, Spring_Tassel_01..03, Spring_Sleeve_L/R_01..02)
# ---------------------------------------------------------------------------
def remaster_unit_sohei() -> None:
    asset_name = "unit_sohei"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Sohei_Mesh", arm)

    sc = SculptAdder(mesh)
    add_chest_lamellar(sc, arm, rows=3, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_TeamOdoshiLace", trim_mat="Mat_UnitGold", add_kusazuri=False)

    # Warrior-monk wooden prayer bead rosary (juzu) draped diagonally across chest!
    ch, _ = get_bone_head_tail(arm, "chest")
    for bi in range(14):
        th = 2.0 * math.pi * bi / 14.0
        pos = ch + Vector((math.cos(th) * 0.44, -0.44 + math.sin(th) * 0.08 if math.sin(th) < 0 else 0.40, 0.36 + math.sin(th) * 0.48))
        sc.add_faceted_orb(pos, 0.056, "Mat_UnitCedarWood" if bi % 4 != 0 else "Mat_UnitGold", {"chest": 1.0}, segs=8, rings=6)

    # Sweeping curved steel Naginata polearm blade + brass collar + flowing tassel (prop-weapon_R)
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    nag_col = wr_h + Vector((0.0, -3.55, 0.14))
    nag_tip = wr_h + Vector((0.0, -4.65, 0.42))
    sc.add_tube([wr_h + Vector((0.0, 2.15, -0.05)), wr_h, nag_col], [0.044, 0.048, 0.046], "Mat_UnitLacquerBlack", [{"prop-weapon_R": 1.0}] * 3, sides=8)
    sc.add_torus_ring(nag_col, Vector((0.0, -1.0, 0.0)), 0.075, 0.028, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=6)
    sc.add_tube(
        [nag_col, nag_col.lerp(nag_tip, 0.45) + Vector((0.0, 0.0, -0.04)), nag_col.lerp(nag_tip, 0.78) + Vector((0.0, 0.0, 0.05)), nag_tip],
        [0.065, 0.125, 0.110, 0.010],
        "Mat_UnitSteel",
        [{"prop-weapon_R": 1.0}] * 4,
        sides=6,
        flatten=0.26,
    )
    tassel_pts = add_tassel_ribbon(
        sc,
        nag_col + Vector((0.0, 0.08, -0.06)),
        "prop-weapon_R",
        length=0.72,
        width=0.18,
        mat_name="Mat_TeamTasselSilk",
        bead_mat="Mat_UnitGold",
        drift=Vector((0.0, 0.16, -1.0)),
    )

    # Fluttering sacred ofuda paper talismans pinned to shoulders & back sash
    pb_h, _ = get_bone_head_tail(arm, "prop-back")
    for oi, x_off in enumerate((-0.34, 0.0, 0.34)):
        o0 = pb_h + Vector((x_off, 0.24, 0.18))
        o1 = o0 + Vector((x_off * 0.2, 0.12, -0.45))
        sc.add_ribbon([o0, o1], [0.16, 0.15], 0.015, [Vector((1.0, 0.0, 0.0))] * 2, "Mat_UnitWashiWhite", [{"prop-back": 1.0}] * 2, width_segs=2)

    # Flowing wide monk kimono sleeves on forearm_L & forearm_R
    sl_l = add_flowing_sleeve(sc, arm, 1.0, "forearm_L", mat_name="Mat_UnitWashiWhite", trim_mat="Mat_TeamOdoshiLace")
    sl_r = add_flowing_sleeve(sc, arm, -1.0, "forearm_R", mat_name="Mat_UnitWashiWhite", trim_mat="Mat_TeamOdoshiLace")
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tassel",
            "parent": "prop-weapon_R",
            "points": tassel_pts,
            "radius": 0.48,
            "blend": 0.82,
            "mat_keywords": ["teamtassel"],
        },
        {
            "prefix": "Spring_Sleeve_L",
            "parent": "forearm_L",
            "points": sl_l,
            "radius": 0.56,
            "blend": 0.78,
            "mat_keywords": ["washiwhite", "odoshi"],
        },
        {
            "prefix": "Spring_Sleeve_R",
            "parent": "forearm_R",
            "points": sl_r,
            "radius": 0.56,
            "blend": 0.78,
            "mat_keywords": ["washiwhite", "odoshi"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=20500,
        max_tris=27500,
        subsurf_overrides={"Sohei_Mesh": 1},
    )


# ---------------------------------------------------------------------------
# 8. UNIT_TEPPO (18k-25k tris, brass-banded tanegashima arquebus, powder flask,
#    bullet pouch, armored jingasa, Spring_Tassel_01..03)
# ---------------------------------------------------------------------------
def remaster_unit_teppo() -> None:
    asset_name = "unit_teppo"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Teppo_Mesh", arm)

    sc = SculptAdder(mesh)
    add_chest_lamellar(sc, arm, rows=3, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_TeamOdoshiLace", trim_mat="Mat_UnitBrass", add_kusazuri=True)
    add_jingasa_detail(sc, arm, rim_mat="Mat_UnitIron", boss_mat="Mat_UnitBrass")

    # Sculpted brass-banded matchlock tanegashima arquebus reinforcement + glowing match ember!
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    # Note: source Teppo_Arquebus runs vertically in rest pose (Z=-1.2..+0.6 relative to prop-weapon_R)
    b0 = wr_h + Vector((0.0, -0.08, -1.25))
    b1 = wr_h + Vector((0.0, -0.10, 0.72))
    sc.add_tube([b0, b0.lerp(b1, 0.5), b1], [0.052, 0.048, 0.054], "Mat_UnitIron", [{"prop-weapon_R": 1.0}] * 3, sides=8)
    for frac in (0.15, 0.42, 0.70, 0.94):
        sc.add_torus_ring(b0.lerp(b1, frac), Vector((0.0, 0.0, 1.0)), 0.062, 0.020, "Mat_UnitBrass", {"prop-weapon_R": 1.0}, major_segs=12, minor_segs=6)
    # Matchlock serpentine + glowing smoldering slow-match ember!
    sc.add_faceted_orb(wr_h + Vector((-0.07, -0.15, -0.18)), 0.042, "Mat_EmberGlow", {"prop-weapon_R": 1.0}, segs=8, rings=6)

    # Powder flask (kayakuire) & leather bullet pouch at waist
    hh, _ = get_bone_head_tail(arm, "hip")
    sc.add_faceted_orb(hh + Vector((0.46, -0.06, 0.06)), 0.14, "Mat_UnitLacquerScarlet", {"hip": 1.0}, segs=12, rings=8, fluting=0.06)
    sc.add_tube([hh + Vector((0.46, -0.06, 0.18)), hh + Vector((0.46, -0.06, 0.30))], [0.042, 0.028], "Mat_UnitBrass", [{"hip": 1.0}] * 2, sides=8)
    sc.add_armor_plate(hh + Vector((-0.44, -0.08, 0.04)), Vector((-1.0, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), 0.28, 0.24, 0.09, 0.04, "Mat_UnitLeather", {"hip": 1.0})

    # Flowing waist match-cord & clan tassel
    pb_h, _ = get_bone_head_tail(arm, "prop-back")
    tassel_pts = add_tassel_ribbon(
        sc,
        pb_h + Vector((0.18, 0.22, -0.32)),
        "prop-back",
        length=0.78,
        width=0.18,
        mat_name="Mat_TeamTasselSilk",
        bead_mat="Mat_UnitBrass",
        drift=Vector((0.08, 0.24, -1.0)),
    )
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tassel",
            "parent": "prop-back",
            "points": tassel_pts,
            "radius": 0.48,
            "blend": 0.82,
            "mat_keywords": ["teamtassel"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=18500,
        max_tris=24500,
        subsurf_overrides={"Teppo_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 9. UNIT_DAIMYO (30k-36k tris, grand ceremonial o-yoroi, monumental gilded crest kabuto,
#    commander cloak Spring_Cloak_01..03, grand war banner Spring_Sashimono_01..03)
# ---------------------------------------------------------------------------
def remaster_unit_daimyo() -> None:
    asset_name = "unit_daimyo"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Daimyo_Mesh", arm)

    sc = SculptAdder(mesh)
    add_chest_lamellar(sc, arm, rows=4, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_TeamOdoshiLace", trim_mat="Mat_UnitGold", add_kusazuri=True)
    add_sode_pauldrons(sc, arm, tiers=4, plate_w=0.66, plate_h=0.22, main_mat="Mat_UnitGold", accent_mat="Mat_UnitLacquerScarlet", lace_mat="Mat_TeamOdoshiLace")
    add_kabuto_horns(sc, arm, span=0.96, height=1.12, mat_name="Mat_UnitGold", add_sun_disk=True)

    # Grand ceremonial warlord sword + gilded hilt
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    sc.add_torus_ring(wr_h + Vector((0.0, -0.18, 0.02)), Vector((0.0, -1.0, 0.0)), 0.13, 0.032, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=16, minor_segs=6)
    sc.add_tube(
        [wr_h + Vector((0, -0.20, 0.02)), wr_h + Vector((0, -1.25, 0.08)), wr_h + Vector((0, -2.50, 0.24))],
        [0.060, 0.054, 0.008],
        "Mat_UnitSteel",
        [{"prop-weapon_R": 1.0}] * 3,
        sides=6,
        flatten=0.24,
    )

    # Grand flowing commander cloak & monumental war banner
    cloak_pts = add_flowing_cloak(sc, arm, width_top=0.96, width_bot=1.42, length=2.25, cloth_mat="Mat_TeamCloakSilk", trim_mat="Mat_UnitGold")
    sash_pts = add_sashimono_banner(sc, arm, pole_height=3.25, banner_w=0.90, banner_h=2.05, pole_mat="Mat_UnitLacquerBlack", cloth_mat="Mat_TeamBannerCloth", trim_mat="Mat_UnitGold")
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Cloak",
            "parent": "cape1",
            "points": cloak_pts,
            "radius": 0.82,
            "blend": 0.80,
            "mat_keywords": ["teamcloak"],
        },
        {
            "prefix": "Spring_Sashimono",
            "parent": "prop-back",
            "points": sash_pts,
            "radius": 0.86,
            "blend": 0.82,
            "mat_keywords": ["teambanner", "sashimono"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=30500,
        max_tris=35500,
        subsurf_overrides={"Daimyo_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 10. UNIT_OZUTSU (22k-30k tris, bronze siege mortar barrel w/ hoops & dragon engraving,
#     heavy timber gun carriage w/ iron-rimmed wheels, gunner crew, Spring_Sashimono_01..03)
# ---------------------------------------------------------------------------
def remaster_unit_ozutsu() -> None:
    asset_name = "unit_ozutsu"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]  # Trebuchet_Armature_Tb_Root (scale=0.26; 1 local = 0.26m)
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "Ozutsu_Mesh", arm)

    sc = SculptAdder(mesh)
    w1_h, _ = get_bone_head_tail(arm, "Tb_weapon_1")
    w2_h, _ = get_bone_head_tail(arm, "Tb_weapon_2")

    # 1) Massive Cast-Bronze Siege Mortar Barrel mounted along Tb_weapon_1/Tb_weapon_2!
    #    Points toward -Y (forward fire direction) with slight heroic mortar elevation!
    b_breech = Vector((0.0, 2.8, 3.6))
    b_mid = Vector((0.0, -0.4, 4.4))
    b_muzzle = Vector((0.0, -4.6, 5.5))
    b_pts = [b_breech, b_breech.lerp(b_mid, 0.5), b_mid, b_mid.lerp(b_muzzle, 0.5), b_muzzle]
    b_rads = [1.02, 0.96, 0.88, 0.80, 0.92]
    b_ws = [{"Tb_weapon_1": 1.0}] * 3 + [{"Tb_weapon_1": 0.65, "Tb_weapon_2": 0.35}, {"Tb_weapon_1": 0.55, "Tb_weapon_2": 0.45}]
    sc.add_tube(b_pts, b_rads, "Mat_UnitBronze", b_ws, sides=16, ridge_amp=0.04, ridge_freq=8.0)

    # Flared bronze muzzle lip + dark bore recess + breech cascabel orb
    b_axis = (b_muzzle - b_breech).normalized()
    sc.add_torus_ring(b_muzzle, b_axis, 0.92, 0.24, "Mat_UnitBrass", {"Tb_weapon_1": 0.55, "Tb_weapon_2": 0.45}, major_segs=20, minor_segs=8)
    sc.add_faceted_orb(b_breech - b_axis * 0.65, 0.52, "Mat_UnitBrass", {"Tb_weapon_1": 1.0}, segs=12, rings=8)
    # Glowing touch-hole ignition vent ember on breech top!
    sc.add_faceted_orb(b_breech + Vector((0.0, 0.0, 1.04)), 0.18, "Mat_EmberGlow", {"Tb_weapon_1": 1.0}, segs=8, rings=6)

    # 5 Heavy Bronze Reinforcement Hoops + Sculpted Coiled Dragon Relief Band around barrel!
    for frac in (0.14, 0.32, 0.52, 0.72, 0.90):
        hp = b_breech.lerp(b_muzzle, frac)
        hr = 1.02 * (1.0 - frac * 0.16)
        sc.add_torus_ring(hp, b_axis, hr, 0.15, "Mat_UnitBrass", {"Tb_weapon_1": 0.8, "Tb_weapon_2": 0.2}, major_segs=20, minor_segs=8)
    # Spiral coiled dragon engraving band wrapping along the bronze barrel
    dr_pts = []
    for di in range(16):
        t = di / 15.0
        ang = t * math.pi * 4.0
        ctr = b_breech.lerp(b_muzzle, 0.20 + t * 0.65)
        r = 0.96 - t * 0.10
        dr_pts.append(ctr + Vector((math.cos(ang) * r, 0.0, math.sin(ang) * r)))
    sc.add_tube(dr_pts, [0.11] * len(dr_pts), "Mat_UnitGold", [{"Tb_weapon_1": 0.85, "Tb_weapon_2": 0.15}] * len(dr_pts), sides=6)

    # Heavy bronze trunnions mounting barrel to timber carriage cheeks
    sc.add_tube([b_mid + Vector((-2.35, 0.0, 0.0)), b_mid + Vector((2.35, 0.0, 0.0))], [0.28, 0.28], "Mat_UnitIron", [{"Tb_Root": 1.0}] * 2, sides=10)

    # 2) Heavy Timber Gun Carriage Side Cheeks + 4 Iron-Rimmed Spoked Artillery Wheels!
    for side in (-1.0, 1.0):
        sc.add_tube(
            [Vector((side * 1.95, 4.6, 1.4)), Vector((side * 1.95, 0.0, 2.6)), Vector((side * 1.95, -3.6, 2.2))],
            [0.52, 0.66, 0.54],
            "Mat_UnitCedarWood",
            [{"Tb_Root": 1.0}] * 3,
            sides=8,
            flatten=0.65,
        )
        # Front & Rear Spoked Wheels with Iron Tire Rims & Brass Hubcaps!
        for wy in (-2.5, 2.8):
            wc = Vector((side * 2.75, wy, 1.65))
            w_ax = Vector((1.0, 0.0, 0.0))
            sc.add_torus_ring(wc, w_ax, 1.55, 0.24, "Mat_UnitCedarWood", {"Tb_Root": 1.0}, major_segs=20, minor_segs=6)
            sc.add_torus_ring(wc, w_ax, 1.72, 0.14, "Mat_UnitIron", {"Tb_Root": 1.0}, major_segs=22, minor_segs=6)
            sc.add_faceted_orb(wc + Vector((side * 0.22, 0.0, 0.0)), 0.38, "Mat_UnitBrass", {"Tb_Root": 1.0}, segs=10, rings=6)
            for sp in range(8):
                ang = 2.0 * math.pi * sp / 8.0
                spoke_end = wc + Vector((0.0, math.cos(ang) * 1.52, math.sin(ang) * 1.52))
                sc.add_tube([wc, spoke_end], [0.14, 0.11], "Mat_UnitCedarWood", [{"Tb_Root": 1.0}] * 2, sides=6)

    # 3) Stacked Cast-Iron Siege Cannonballs near prop_ammo_1 / prop_ammo_2
    for bone_n in ("prop_ammo_1", "prop_ammo_2"):
        ah, _ = get_bone_head_tail(arm, bone_n)
        for ox, oy, oz in ((-0.55, 0.0, 0.55), (0.55, 0.0, 0.55), (0.0, 0.55, 0.55), (0.0, 0.18, 1.32)):
            sc.add_faceted_orb(ah + Vector((ox, oy, oz)), 0.48, "Mat_UnitIron", {bone_n: 1.0}, segs=10, rings=8)

    # 4) Sculpted Sengoku Armored Gunner Crew (Master Cannonier + Ammo Loader)!
    for eng_bone, has_linstock in (("prop_engineer_1", True), ("prop_engineer_3", False)):
        eh, _ = get_bone_head_tail(arm, eng_bone)
        base_p = Vector((eh.x, eh.y + 3.2, 0.0))
        # Legs + Armored Torso + Head + Jingasa War Hat!
        for lx in (-0.36, 0.36):
            sc.add_tube([base_p + Vector((lx, 0.0, 0.0)), base_p + Vector((lx, 0.0, 2.5))], [0.28, 0.34], "Mat_UnitMidnightCloth", [{eng_bone: 1.0}] * 2, sides=8)
        sc.add_tube([base_p + Vector((0.0, 0.0, 2.3)), base_p + Vector((0.0, 0.0, 4.7))], [0.68, 0.78], "Mat_UnitLacquerBlack", [{eng_bone: 1.0}] * 2, sides=10, flatten=0.72)
        sc.add_armor_plate(base_p + Vector((0.0, -0.58, 3.6)), Vector((0.0, -1.0, 0.0)), Vector((1.0, 0.0, 0.0)), 1.25, 1.45, 0.12, 0.18, "Mat_TeamOdoshiLace", {eng_bone: 1.0})
        sc.add_faceted_orb(base_p + Vector((0.0, 0.0, 5.45)), 0.48, "Mat_UnitSkin", {eng_bone: 1.0}, segs=10, rings=8)
        sc.add_torus_ring(base_p + Vector((0.0, 0.0, 5.75)), Vector((0.0, 0.0, 1.0)), 1.02, 0.16, "Mat_UnitIron", {eng_bone: 1.0}, major_segs=18, minor_segs=6)
        sc.add_tube([base_p + Vector((0.0, 0.0, 5.75)), base_p + Vector((0.0, 0.0, 6.45))], [0.95, 0.14], "Mat_UnitLacquerBlack", [{eng_bone: 1.0}] * 2, sides=12)
        for sx in (-1.0, 1.0):
            sc.add_tube(
                [base_p + Vector((sx * 0.85, 0.0, 4.4)), base_p + Vector((sx * 1.15, -0.85, 3.2))],
                [0.26, 0.22],
                "Mat_UnitLacquerBlack",
                [{eng_bone: 1.0}] * 2,
                sides=8,
            )
        if has_linstock:
            # Blazing ignition linstock pole held by Master Cannonier
            l_bot = base_p + Vector((-1.15, -0.85, 1.5))
            l_top = base_p + Vector((-1.15, -1.55, 5.6))
            sc.add_tube([l_bot, l_top], [0.09, 0.07], "Mat_UnitCedarWood", [{eng_bone: 1.0}] * 2, sides=6)
            sc.add_faceted_orb(l_top + Vector((0.0, 0.0, 0.12)), 0.22, "Mat_EmberGlow", {eng_bone: 1.0}, segs=8, rings=6)

    # 5) Proud Clan Siege Nobori War Flag with Spring_Sashimono_01..03 (carries team_alpha = 0.0!)
    fp_base = Vector((2.25, 3.8, 1.4))
    fp_top = Vector((2.25, 3.8, 10.2))
    sc.add_tube([fp_base, fp_top], [0.16, 0.11], "Mat_UnitCedarWood", [{"Tb_Root": 1.0}] * 2, sides=8)
    sc.add_tube([fp_top, fp_top + Vector((0.0, 2.4, 0.0))], [0.10, 0.09], "Mat_UnitCedarWood", [{"Tb_Root": 1.0}] * 2, sides=6)
    sc.add_faceted_orb(fp_top + Vector((0.0, 0.0, 0.24)), 0.22, "Mat_UnitGold", {"Tb_Root": 1.0}, segs=10, rings=6)
    sash_pts = [
        fp_top + Vector((0.0, 1.25, -0.20)),
        fp_top + Vector((0.15, 1.55, -2.10)),
        fp_top + Vector((-0.15, 1.95, -4.05)),
        fp_top + Vector((0.10, 2.25, -5.95)),
    ]
    sc.add_ribbon(sash_pts, [2.35, 2.40, 2.30, 2.20], 0.09, [Vector((0.0, 1.0, 0.0))] * 4, "Mat_TeamBannerCloth", [{"Tb_Root": 1.0}] * 4, width_segs=5, wave_amp=0.14)
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Sashimono",
            "parent": "Tb_Root",
            "points": sash_pts,
            "radius": 2.4,
            "blend": 0.82,
            "mat_keywords": ["teambanner"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=22500,
        max_tris=29500,
        disp_strength=0.0034,
        subsurf_overrides={"Ozutsu_Mesh": 1},
        asset_scale=0.26,
    )


# ---------------------------------------------------------------------------
# 11. UNIT_TERRACOTTA_WARRIOR (20k-28k tris, cracked ancient clay lamellar,
#     PRESERVE TerracottaEyes SEPARATE with bright emission, 9 NLA clips, alpha=1.0!)
# ---------------------------------------------------------------------------
def remaster_unit_terracotta_warrior() -> None:
    asset_name = "unit_terracotta_warrior"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    arm = armatures[0]  # Terracotta_Warrior (scale=1.0; 1 local = 1.0m)
    ta = init_shared_unit_materials()

    body_mesh = next(m for m in raw_meshes if "eye" not in m.name.lower())
    eyes_mesh = next(m for m in raw_meshes if "eye" in m.name.lower())
    body_mesh.name = "Terracotta_Warrior_Mesh"
    body_mesh.data.name = "Terracotta_Warrior_Mesh"
    eyes_mesh.name = "TerracottaEyes"
    eyes_mesh.data.name = "TerracottaEyes"

    # Give TerracottaEyes vivid molten golden-amber emission in emission.png!
    eye_glow_mat = ensure_material(
        "Mat_TerracottaEyes_Glow",
        base_color=(1.0, 0.86, 0.28),
        roughness=0.16,
        metallic=0.0,
        emission=(1.0, 0.72, 0.14),
        emission_strength=2.2,
    )
    eyes_mesh.data.materials.clear()
    eyes_mesh.data.materials.append(eye_glow_mat)
    for p in eyes_mesh.data.polygons:
        p.material_index = 0

    # Sculpt authentic Qin Dynasty cracked clay lamellar shoulder/chest armor & bronze ge halberd
    sc = SculptAdder(body_mesh)
    sp2_h, _ = get_bone_head_tail(arm, "Spine2")
    pel_h, _ = get_bone_head_tail(arm, "Pelvis")
    hd_h, _ = get_bone_head_tail(arm, "Head")
    wp_h, _ = get_bone_head_tail(arm, "Weapon")

    # Square Qin lamellar shoulder pauldrons on UpperArmL / UpperArmR
    for side, abone in ((1.0, "UpperArmL"), (-1.0, "UpperArmR")):
        ah, _ = get_bone_head_tail(arm, abone)
        for ti in range(3):
            sc.add_armor_plate(
                center=ah + Vector((side * (0.11 + ti * 0.015), 0.0, 0.04 - ti * 0.095)),
                normal=Vector((side * 0.90, 0.0, 0.35)),
                tangent=Vector((0.0, 1.0, 0.0)),
                width=0.24 - ti * 0.015,
                height=0.088,
                thickness=0.018,
                curve=0.035,
                mat_name="Mat_UnitTerracottaClay",
                weights={abone: 1.0},
                segs_u=4,
                segs_v=3,
            )

    # Tiered clay lamellar chest & waist square armor plates
    for ri in range(3):
        sc.add_armor_plate(
            center=sp2_h + Vector((0.0, -0.17, 0.14 - ri * 0.10)),
            normal=Vector((0.0, -1.0, 0.04)),
            tangent=Vector((1.0, 0.0, 0.0)),
            width=0.36,
            height=0.092,
            thickness=0.020,
            curve=0.06,
            mat_name="Mat_UnitTerracottaClay",
            weights={"Spine2": 0.75, "Spine1": 0.25},
            segs_u=5,
            segs_v=3,
        )

    # Patinated antique Qin bronze ge dagger-axe/halberd ferrule & cross-blade on Weapon
    sc.add_torus_ring(wp_h + Vector((0.0, 0.0, 0.85)), Vector((0.0, 0.0, 1.0)), 0.036, 0.014, "Mat_UnitQinBronze", {"Weapon": 1.0}, major_segs=12, minor_segs=6)
    sc.add_tube(
        [wp_h + Vector((0.0, 0.0, 0.85)), wp_h + Vector((0.0, -0.22, 0.82)), wp_h + Vector((0.0, -0.44, 0.74))],
        [0.038, 0.048, 0.008],
        "Mat_UnitQinBronze",
        [{"Weapon": 1.0}] * 3,
        sides=6,
        flatten=0.28,
    )

    # Qin warrior topknot headband ribbon + sculpted clay-draped waist belt tassel (Spring_Tassel_01..03)
    sc.add_torus_ring(hd_h + Vector((0.0, 0.02, 0.14)), Vector((0.0, 0.0, 1.0)), 0.12, 0.018, "Mat_UnitTerracottaClay", {"Head": 1.0}, major_segs=16, minor_segs=6)
    tassel_pts = add_tassel_ribbon(
        sc,
        pel_h + Vector((0.18, -0.14, 0.02)),
        "Pelvis",
        length=0.42,
        width=0.095,
        mat_name="Mat_UnitTerracottaClay",
        bead_mat="Mat_UnitQinBronze",
        drift=Vector((0.08, -0.12, -1.0)),
    )
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tassel",
            "parent": "Pelvis",
            "points": tassel_pts,
            "radius": 0.24,
            "blend": 0.65,
            "target_meshes": ["Terracotta_Warrior_Mesh"],
            "mat_keywords": ["terracottaclay"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[body_mesh, eyes_mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=20500,
        max_tris=27500,
        disp_strength=0.0050,
        subsurf_overrides={"Terracotta_Warrior_Mesh": 2, "TerracottaEyes": 1},
        is_team_colored=False,  # CRITICAL: Terracotta Warrior keeps alpha=1.0 (no clan tint!)
        min_lod3_tris=60,
        asset_scale=1.0,
    )


# ===========================================================================
# PART 2: 5 BRAND-NEW UNIQUE CLAN UNIT MODELS (24k-35k tris, bespoke 4K silhouettes!)
# ===========================================================================

# ---------------------------------------------------------------------------
# 12. UNIT_ODA_TANEGASHIMA (from unit_teppo rig/NLA)
#     Black-and-scarlet Oda lacquer tosei-gusoku pauldrons, gilded 5-petal mokko crest,
#     triple brass powder-flask bandolier, elongated dragon-engraved arquebus,
#     tall Oda sashimono war banner (Spring_Sashimono_01..03)!
# ---------------------------------------------------------------------------
def remaster_unit_oda_tanegashima() -> None:
    asset_name = "unit_oda_tanegashima"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / "unit_teppo.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "OdaTanegashima_Mesh", arm)

    sc = SculptAdder(mesh)
    # Black-and-scarlet Oda lacquer tosei-gusoku cuirass & bold flared shoulder pauldrons!
    add_chest_lamellar(sc, arm, rows=4, plate_mat="Mat_UnitLacquerBlack", lace_mat="Mat_UnitLacquerScarlet", trim_mat="Mat_UnitGold", add_kusazuri=True)
    add_sode_pauldrons(sc, arm, tiers=4, plate_w=0.60, plate_h=0.20, main_mat="Mat_UnitLacquerBlack", accent_mat="Mat_UnitGold", lace_mat="Mat_UnitLacquerScarlet")
    add_jingasa_detail(sc, arm, rim_mat="Mat_UnitLacquerScarlet", boss_mat="Mat_UnitGold")

    # Bespoke Gilded 5-Petal Oda MOKKO Kabuto Crest mounted boldly on helmet front!
    hel_h, _ = get_bone_head_tail(arm, "prop-helmet")
    crest_c = hel_h + Vector((0.0, -0.34, 0.54))
    sc.add_faceted_orb(crest_c, 0.085, "Mat_UnitLacquerScarlet", {"prop-helmet": 1.0}, segs=10, rings=6)
    for k in range(5):
        ang = 2.0 * math.pi * k / 5.0 + math.pi * 0.5
        pet_c = crest_c + Vector((math.cos(ang) * 0.21, -0.02, math.sin(ang) * 0.21))
        sc.add_torus_ring(pet_c, Vector((0.0, -1.0, 0.0)), 0.11, 0.036, "Mat_UnitGold", {"prop-helmet": 1.0}, major_segs=14, minor_segs=6)
    # Outer gilded halo framing the 5-petal mokko
    sc.add_torus_ring(crest_c, Vector((0.0, -1.0, 0.0)), 0.34, 0.028, "Mat_UnitGold", {"prop-helmet": 1.0}, major_segs=24, minor_segs=6)

    # TRIPLE BRASS POWDER-FLASK BANDOLIER slung diagonally across chest!
    ch, _ = get_bone_head_tail(arm, "chest")
    band_start = ch + Vector((0.46, -0.34, 0.58))
    band_mid = ch + Vector((0.0, -0.44, 0.14))
    band_end = ch + Vector((-0.44, -0.34, -0.34))
    sc.add_ribbon([band_start, band_mid, band_end], [0.16, 0.18, 0.16], 0.032, [Vector((0.65, 0.0, 0.75))] * 3, "Mat_UnitLeather", [{"chest": 1.0}] * 3, width_segs=3)
    for frac in (0.20, 0.50, 0.80):
        fp = band_start.lerp(band_end, frac) + Vector((0.0, -0.09, -0.02))
        sc.add_tube(
            [fp + Vector((0.0, 0.0, 0.16)), fp + Vector((0.0, 0.0, -0.18))],
            [0.056, 0.068],
            "Mat_UnitBrass",
            [{"chest": 1.0}] * 2,
            sides=10,
        )
        sc.add_torus_ring(fp + Vector((0.0, 0.0, 0.16)), Vector((0.0, 0.0, 1.0)), 0.058, 0.018, "Mat_UnitGold", {"chest": 1.0}, major_segs=12, minor_segs=5)
        sc.add_faceted_orb(fp + Vector((0.0, 0.0, -0.19)), 0.064, "Mat_UnitLacquerScarlet", {"chest": 1.0}, segs=8, rings=6)

    # ELONGATED DRAGON-ENGRAVED TANEGASHIMA ARQUEBUS on prop-weapon_R!
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    b0 = wr_h + Vector((0.0, -0.08, -1.65))
    b1 = wr_h + Vector((0.0, -0.10, 1.38))
    sc.add_tube([b0, b0.lerp(b1, 0.5), b1], [0.058, 0.054, 0.062], "Mat_UnitIron", [{"prop-weapon_R": 1.0}] * 3, sides=8, ridge_amp=0.05, ridge_freq=8.0)
    # Coiled golden dragon engraving wrapping the elongated barrel + 6 brass reinforcement bands
    for frac in (0.10, 0.28, 0.46, 0.64, 0.82, 0.96):
        sc.add_torus_ring(b0.lerp(b1, frac), Vector((0.0, 0.0, 1.0)), 0.072, 0.022, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=6)
    dr_pts = []
    for di in range(14):
        t = di / 13.0
        ang = t * math.pi * 4.0
        p = b0.lerp(b1, 0.22 + t * 0.64) + Vector((math.cos(ang) * 0.072, math.sin(ang) * 0.072, 0.0))
        dr_pts.append(p)
    sc.add_tube(dr_pts, [0.018] * len(dr_pts), "Mat_UnitGold", [{"prop-weapon_R": 1.0}] * len(dr_pts), sides=5)
    # Glowing slow-match ember at lock
    sc.add_faceted_orb(wr_h + Vector((-0.08, -0.16, -0.18)), 0.048, "Mat_EmberGlow", {"prop-weapon_R": 1.0}, segs=8, rings=6)

    # Tall Oda Sashimono War Banner (Spring_Sashimono_01..03)
    sash_pts = add_sashimono_banner(
        sc,
        arm,
        pole_height=3.05,
        banner_w=0.82,
        banner_h=1.90,
        pole_mat="Mat_UnitLacquerBlack",
        cloth_mat="Mat_TeamBannerCloth",
        trim_mat="Mat_UnitGold",
    )
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Sashimono",
            "parent": "prop-back",
            "points": sash_pts,
            "radius": 0.78,
            "blend": 0.82,
            "mat_keywords": ["teambanner"],
        }
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=24500,
        max_tris=33500,
        subsurf_overrides={"OdaTanegashima_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 13. UNIT_TAKEDA_AKAZONAE (from unit_cavalry DUAL-SKIN rig/NLA)
# ---------------------------------------------------------------------------
def remaster_unit_takeda_akazonae() -> None:
    _remaster_cavalry_shared("unit_takeda_akazonae", is_akazonae=True, min_tris=26500, max_tris=34500)


# ---------------------------------------------------------------------------
# 14. UNIT_TOKUGAWA_HATAMOTO (from unit_samurai rig/NLA)
#     Golden Shogunate Guard — heavy gilded o-yoroi breastplate & flared sode,
#     towering golden crescent-horned kabuto, sculpted heavy gilded tate arm shield
#     on left forearm, flowing cape (Spring_Cloak_01..03) & royal banner (Spring_Sashimono_01..03)!
# ---------------------------------------------------------------------------
def remaster_unit_tokugawa_hatamoto() -> None:
    asset_name = "unit_tokugawa_hatamoto"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / "unit_samurai.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "TokugawaHatamoto_Mesh", arm)

    sc = SculptAdder(mesh)
    # Heavy gilded o-yoroi breastplate & wide flared golden sode shoulder guards!
    add_chest_lamellar(sc, arm, rows=4, plate_mat="Mat_UnitGold", lace_mat="Mat_UnitLacquerBlack", trim_mat="Mat_UnitGold", add_kusazuri=True)
    add_sode_pauldrons(sc, arm, tiers=4, plate_w=0.68, plate_h=0.22, main_mat="Mat_UnitGold", accent_mat="Mat_UnitGold", lace_mat="Mat_UnitLacquerBlack")

    # Towering golden crescent-horned kabuto!
    add_kabuto_horns(sc, arm, span=1.02, height=1.22, mat_name="Mat_UnitGold", add_sun_disk=True)
    hel_h, _ = get_bone_head_tail(arm, "prop-helmet")
    # Extra central crescent blade finial rising between the horns
    sc.add_torus_ring(hel_h + Vector((0.0, -0.34, 0.72)), Vector((0.0, -1.0, 0.0)), 0.24, 0.042, "Mat_UnitGold", {"prop-helmet": 1.0}, major_segs=18, minor_segs=6)

    # SCULPTED HEAVY GILDED TATE ARM SHIELD mounted prominently on left forearm!
    fl_h, fl_t = get_bone_head_tail(arm, "forearm_L")
    sh_ctr = fl_h.lerp(fl_t, 0.55) + Vector((0.36, -0.18, -0.06))
    # Main curved rectangular-arched armored shield body (team-tinted lacquer core + heavy gold frame!)
    sc.add_armor_plate(
        center=sh_ctr,
        normal=Vector((0.86, -0.50, 0.05)),
        tangent=Vector((0.50, 0.86, 0.0)),
        width=0.92,
        height=1.58,
        thickness=0.075,
        curve=0.14,
        mat_name="Mat_UnitLacquerBlack",
        weights={"forearm_L": 1.0},
        segs_u=6,
        segs_v=6,
    )
    # Heavy gilded outer border frame ribs & central sculpted Tokugawa gilded boss medallion!
    s_n = Vector((0.86, -0.50, 0.05)).normalized()
    s_t = Vector((0.50, 0.86, 0.0)).normalized()
    s_u = Vector((0.0, 0.0, 1.0))
    for v_s in (-0.72, 0.0, 0.72):
        p_l = sh_ctr + s_t * -0.44 + s_u * v_s + s_n * 0.06
        p_r = sh_ctr + s_t * 0.44 + s_u * v_s + s_n * 0.06
        sc.add_tube([p_l, p_l.lerp(p_r, 0.5) + s_n * 0.08, p_r], [0.048, 0.052, 0.048], "Mat_UnitGold", [{"forearm_L": 1.0}] * 3, sides=6)
    for u_s in (-0.42, 0.42):
        p_b = sh_ctr + s_t * u_s + s_u * -0.74 + s_n * 0.05
        p_t = sh_ctr + s_t * u_s + s_u * 0.74 + s_n * 0.05
        sc.add_tube([p_b, p_b.lerp(p_t, 0.5) + s_n * 0.08, p_t], [0.050, 0.054, 0.050], "Mat_UnitGold", [{"forearm_L": 1.0}] * 3, sides=6)
    # Central 3-leaf Tokugawa Aoi gilded boss!
    boss_c = sh_ctr + s_n * 0.16
    sc.add_torus_ring(boss_c, s_n, 0.24, 0.044, "Mat_UnitGold", {"forearm_L": 1.0}, major_segs=20, minor_segs=6)
    for k in range(3):
        ang = 2.0 * math.pi * k / 3.0 + math.pi * 0.5
        leaf = boss_c + s_t * (math.cos(ang) * 0.11) + s_u * (math.sin(ang) * 0.11)
        sc.add_faceted_orb(leaf, 0.082, "Mat_UnitGold", {"forearm_L": 1.0}, segs=10, rings=6)

    # Masterwork gilded katana blade
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    sc.add_torus_ring(wr_h + Vector((0.0, -0.18, 0.02)), Vector((0.0, -1.0, 0.0)), 0.13, 0.032, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=16, minor_segs=6)
    sc.add_tube(
        [wr_h + Vector((0, -0.20, 0.02)), wr_h + Vector((0, -1.25, 0.08)), wr_h + Vector((0, -2.42, 0.22))],
        [0.058, 0.052, 0.008],
        "Mat_UnitSteel",
        [{"prop-weapon_R": 1.0}] * 3,
        sides=6,
        flatten=0.24,
    )

    # Long flowing Shogunate cape + royal banner!
    cloak_pts = add_flowing_cloak(sc, arm, width_top=0.96, width_bot=1.42, length=2.25, cloth_mat="Mat_TeamCloakSilk", trim_mat="Mat_UnitGold")
    sash_pts = add_sashimono_banner(sc, arm, pole_height=3.20, banner_w=0.88, banner_h=2.00, pole_mat="Mat_UnitGold", cloth_mat="Mat_TeamBannerCloth", trim_mat="Mat_UnitGold")
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Cloak",
            "parent": "cape1",
            "points": cloak_pts,
            "radius": 0.84,
            "blend": 0.80,
            "mat_keywords": ["teamcloak"],
        },
        {
            "prefix": "Spring_Sashimono",
            "parent": "prop-back",
            "points": sash_pts,
            "radius": 0.84,
            "blend": 0.82,
            "mat_keywords": ["teambanner"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=25500,
        max_tris=34500,
        subsurf_overrides={"TokugawaHatamoto_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 15. UNIT_IGA_JONIN (from unit_shinobi rig/NLA)
#     Shadow Master — amethyst-crimson oni half-mask w/ glowing eyes (emission.png),
#     twin shoulder poison-vial bandolier, fanned triple poisoned kunai (emerald venom glow!),
#     billowing midnight scarf (Spring_Cloak_01..03) & flowing headband ribbons (Spring_Hair_01..03)!
# ---------------------------------------------------------------------------
def remaster_unit_iga_jonin() -> None:
    asset_name = "unit_iga_jonin"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / "unit_shinobi.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    # Remove base KitsuneMask and plain swords so bespoke Oni Half-Mask & Triple Venom Kunai shine cleanly!
    raw_meshes = remove_mesh_objs(raw_meshes, ["KitsuneMask", "curved_dao"])
    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "IgaJonin_Mesh", arm)

    sc = SculptAdder(mesh)
    # 1) Sculpted AMETHYST-CRIMSON ONI HALF-MASK with curved ivory fangs & GLOWING EYES!
    hd_h, _ = get_bone_head_tail(arm, "prop-head")
    face_c = hd_h + Vector((0.0, -0.26, 0.16))
    # Fierce sculpted mask shell (cheeks + nose + jaw)
    sc.add_armor_plate(face_c + Vector((0.0, -0.02, -0.04)), Vector((0.0, -1.0, 0.0)), Vector((1.0, 0.0, 0.0)), 0.44, 0.36, 0.055, 0.14, "Mat_UnitOniAmethyst", {"prop-head": 1.0}, segs_u=6, segs_v=5)
    # Fierce furrowed brow ridges + twin short oni horns on temples
    for side in (-1.0, 1.0):
        sc.add_tube(
            [face_c + Vector((side * 0.04, -0.07, 0.14)), face_c + Vector((side * 0.19, -0.04, 0.22))],
            [0.032, 0.024],
            "Mat_UnitLacquerCrimson",
            [{"prop-head": 1.0}] * 2,
            sides=6,
        )
        sc.add_tube(
            [face_c + Vector((side * 0.16, -0.02, 0.24)), face_c + Vector((side * 0.28, -0.10, 0.42)), face_c + Vector((side * 0.26, -0.04, 0.56))],
            [0.046, 0.032, 0.008],
            "Mat_UnitGold",
            [{"prop-head": 1.0}] * 3,
            sides=6,
        )
        # Glowing amethyst-crimson demon eyes!
        sc.add_faceted_orb(face_c + Vector((side * 0.10, -0.08, 0.10)), 0.046, "Mat_OniEyeGlow", {"prop-head": 1.0}, segs=8, rings=6)
        # Upturned ivory oni fangs at jaw corners!
        sc.add_tube(
            [face_c + Vector((side * 0.11, -0.07, -0.14)), face_c + Vector((side * 0.13, -0.12, -0.04)), face_c + Vector((side * 0.11, -0.11, 0.04))],
            [0.028, 0.020, 0.005],
            "Mat_UnitIvory",
            [{"prop-head": 1.0}] * 3,
            sides=5,
        )

    # 2) TWIN SHOULDER POISON-VIAL BANDOLIER (6 glowing emerald-venom vials across both shoulders!)
    ch, _ = get_bone_head_tail(arm, "chest")
    for side in (-1.0, 1.0):
        s0 = ch + Vector((side * 0.46, -0.32, 0.54))
        s1 = ch + Vector((0.0, -0.44, 0.12))
        s2 = ch + Vector((-side * 0.44, -0.32, -0.32))
        sc.add_ribbon([s0, s1, s2], [0.13, 0.14, 0.13], 0.026, [Vector((0.7 * side, 0.0, 0.7))] * 3, "Mat_UnitLeather", [{"chest": 1.0}] * 3, width_segs=3)
        for frac in (0.18, 0.36, 0.68):
            vp = s0.lerp(s2, frac) + Vector((0.0, -0.08, 0.0))
            sc.add_tube([vp + Vector((0, 0, 0.11)), vp + Vector((0, 0, -0.11))], [0.036, 0.038], "Mat_VenomGlow", [{"chest": 1.0}] * 2, sides=8)
            sc.add_torus_ring(vp + Vector((0, 0, 0.11)), Vector((0, 0, 1)), 0.040, 0.014, "Mat_UnitIron", {"chest": 1.0}, major_segs=10, minor_segs=5)

    # Armored shadow shoulder blades
    add_sode_pauldrons(sc, arm, tiers=2, plate_w=0.46, plate_h=0.16, main_mat="Mat_UnitMidnightCloth", accent_mat="Mat_UnitOniAmethyst", lace_mat="Mat_UnitLacquerBlack")

    # 3) FANNED TRIPLE POISONED KUNAI in BOTH hands with EMERALD VENOM GLOW!
    for wbone in ("prop-weapon_R", "prop-weapon_L"):
        wh, _ = get_bone_head_tail(arm, wbone)
        for fan_deg in (-24.0, 0.0, 24.0):
            rad = math.radians(fan_deg)
            fwd = Vector((math.sin(rad), -math.cos(rad), 0.08)).normalized()
            k0 = wh + fwd * 0.05
            k1 = wh + fwd * 0.36
            k2 = wh + fwd * 0.64
            k3 = wh + fwd * 1.12
            # Iron grip + pommel ring
            sc.add_tube([wh - fwd * 0.14, k1], [0.024, 0.028], "Mat_UnitIron", [{wbone: 1.0}] * 2, sides=6)
            sc.add_torus_ring(wh - fwd * 0.20, Vector((0, 0, 1)), 0.048, 0.014, "Mat_UnitIron", {wbone: 1.0}, major_segs=10, minor_segs=4)
            # Broad steel leaf blade + glowing EMERALD VENOM tip & cutting edge!
            sc.add_tube([k1, k2], [0.038, 0.088], "Mat_UnitSteel", [{wbone: 1.0}] * 2, sides=4, flatten=0.28)
            sc.add_tube([k2, k2.lerp(k3, 0.5), k3], [0.088, 0.056, 0.008], "Mat_VenomGlow", [{wbone: 1.0}] * 3, sides=4, flatten=0.26)

    # 4) BILLOWING MIDNIGHT-AND-TEAM SHADOW SCARF (Spring_Cloak_01..03)
    c1h, _ = get_bone_head_tail(arm, "cape1")
    scarf_pts = [
        c1h + Vector((0.0, 0.16, 0.18)),
        c1h + Vector((0.08, 0.58, -0.32)),
        c1h + Vector((-0.08, 1.08, -0.96)),
        c1h + Vector((0.06, 1.56, -1.62)),
    ]
    sc.add_ribbon(scarf_pts, [0.58, 0.72, 0.64, 0.36], 0.034, [Vector((1.0, 0.0, 0.0))] * 4, "Mat_TeamScarf", [{"cape1": 1.0}] * 4, width_segs=5, wave_amp=0.055)
    # Layered midnight outer scarf cowl
    sc.add_torus_ring(c1h + Vector((0.0, -0.18, 0.22)), Vector((0.0, 0.0, 1.0)), 0.34, 0.09, "Mat_UnitMidnightCloth", {"chest": 0.5, "neck": 0.5}, major_segs=18, minor_segs=6)

    # 5) LONG FLOWING HEADBAND RIBBONS (Spring_Hair_01..03!)
    hb_pts = [
        hd_h + Vector((0.0, 0.28, 0.28)),
        hd_h + Vector((0.06, 0.72, 0.18)),
        hd_h + Vector((-0.06, 1.18, -0.02)),
        hd_h + Vector((0.04, 1.62, -0.28)),
    ]
    for side in (-1.0, 1.0):
        r_pts = [p + Vector((side * (0.08 + i * 0.06), 0.0, -i * 0.03)) for i, p in enumerate(hb_pts)]
        sc.add_ribbon(r_pts, [0.14, 0.15, 0.12, 0.05], 0.020, [Vector((1.0, 0.0, 0.0))] * 4, "Mat_UnitOniAmethyst" if side > 0 else "Mat_TeamScarf", [{"head": 1.0}] * 4, width_segs=3, wave_amp=0.03)
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Cloak",
            "parent": "cape1",
            "points": scarf_pts,
            "radius": 0.76,
            "blend": 0.84,
            "mat_keywords": ["teamscarf", "scarf"],
        },
        {
            "prefix": "Spring_Hair",
            "parent": "head",
            "points": hb_pts,
            "radius": 0.62,
            "blend": 0.84,
            "mat_keywords": ["teamscarf", "oniamethyst"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=24500,
        max_tris=33500,
        subsurf_overrides={"IgaJonin_Mesh": 2},
    )


# ---------------------------------------------------------------------------
# 16. UNIT_UESUGI_YAMABUSHI (from unit_sohei rig/NLA)
#     Mountain Ascetic Mystic — tokin forehead pillbox cap, heavy yamabushi pom-pom
#     suzakake stole, ringed brass mystic staff shakujo w/ glowing spirit orb (emission.png),
#     spiral conch shell horn horagai at waist, floating radiant ofuda talismans &
#     flowing sleeves (Spring_Sleeve_L/R_01..02)!
# ---------------------------------------------------------------------------
def remaster_unit_uesugi_yamabushi() -> None:
    asset_name = "unit_uesugi_yamabushi"
    armatures, raw_meshes, _ = import_unit_glb(SRC_MODELS_DIR / "unit_sohei.glb")
    arm = armatures[0]
    ta = init_shared_unit_materials()

    # Replace Sohei's crown & plain naginata with authentic Yamabushi Tokin cap & Ringed Brass Shakujo Staff!
    raw_meshes = remove_mesh_objs(raw_meshes, ["TenganCrown", "Mesh-mesh"])
    for m in raw_meshes:
        convert_bone_parented_to_skinned(m)
    mesh = join_skinned_meshes(raw_meshes, "UesugiYamabushi_Mesh", arm)

    sc = SculptAdder(mesh)

    # 1) Iconic Black-and-Gold TOKIN Forehead Pillbox Cap + braided white cords!
    hel_h, _ = get_bone_head_tail(arm, "prop-helmet")
    tokin_base = hel_h + Vector((0.0, -0.26, 0.36))
    tokin_top = tokin_base + Vector((0.0, -0.14, 0.24))
    sc.add_tube([tokin_base, tokin_top], [0.16, 0.14], "Mat_UnitLacquerBlack", [{"prop-helmet": 1.0}] * 2, sides=12, ridge_amp=0.10, ridge_freq=12.0)
    sc.add_torus_ring(tokin_top, (tokin_top - tokin_base).normalized(), 0.145, 0.022, "Mat_UnitGold", {"prop-helmet": 1.0}, major_segs=16, minor_segs=6)
    # Braided white straps wrapping around head
    sc.add_torus_ring(hel_h + Vector((0.0, 0.0, 0.28)), Vector((0.0, 0.15, 0.98)), 0.31, 0.024, "Mat_UnitWashiWhite", {"prop-helmet": 1.0}, major_segs=20, minor_segs=6)

    # 2) Heavy YAMABUSHI POM-POM SUZAKAKE / YUIGESA STOLE across chest & shoulders!
    ch, _ = get_bone_head_tail(arm, "chest")
    for side in (-1.0, 1.0):
        stole_pts = [
            ch + Vector((side * 0.26, 0.34, 0.44)),
            ch + Vector((side * 0.34, 0.02, 0.60)),
            ch + Vector((side * 0.30, -0.38, 0.38)),
            ch + Vector((side * 0.28, -0.44, -0.22)),
            ch + Vector((side * 0.28, -0.42, -0.82)),
        ]
        sc.add_ribbon(stole_pts, [0.24, 0.26, 0.26, 0.24, 0.22], 0.036, [Vector((1.0, 0.0, 0.0))] * 5, "Mat_TeamBannerCloth", [{"chest": 1.0}] * 5, width_segs=4)
        # 3 Plump sculpted white braided silk pom-poms per side (6 total!)
        for pz in (0.36, -0.02, -0.42):
            sc.add_faceted_orb(
                ch + Vector((side * 0.31, -0.49, pz)),
                0.135,
                "Mat_UnitWashiWhite",
                {"chest": 1.0},
                segs=12,
                rings=8,
                fluting=0.14,
            )

    # 3) RINGED BRASS MYSTIC STAFF SHAKUJO with GLOWING SPIRIT ORB on prop-weapon_R!
    wr_h, _ = get_bone_head_tail(arm, "prop-weapon_R")
    st_butt = wr_h + Vector((0.0, 1.85, -0.08))
    st_col = wr_h + Vector((0.0, -2.55, 0.12))
    st_fin = wr_h + Vector((0.0, -3.15, 0.16))
    sc.add_tube([st_butt, wr_h, st_col], [0.048, 0.052, 0.056], "Mat_UnitCedarWood", [{"prop-weapon_R": 1.0}] * 3, sides=8)
    sc.add_torus_ring(st_col, Vector((0.0, -1.0, 0.0)), 0.095, 0.032, "Mat_UnitBrass", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=6)
    # Ornate brass leaf-shaped pewter/brass finial ring (kankaku)
    fin_c = st_col.lerp(st_fin, 0.60)
    sc.add_torus_ring(fin_c, Vector((1.0, 0.0, 0.0)), 0.34, 0.045, "Mat_UnitGold", {"prop-weapon_R": 1.0}, major_segs=22, minor_segs=8)
    sc.add_tube([fin_c + Vector((0.0, -0.32, 0.0)), fin_c + Vector((0.0, -0.68, 0.0))], [0.055, 0.010], "Mat_UnitGold", [{"prop-weapon_R": 1.0}] * 2, sides=6)
    # 6 Rattling Brass Rings threaded onto the Shakujo finial!
    for side in (-1.0, 1.0):
        for ri, ang_deg in enumerate((-45.0, 0.0, 45.0)):
            ang = math.radians(ang_deg)
            rc = fin_c + Vector((side * 0.04, -math.cos(ang) * 0.34, math.sin(ang) * 0.34))
            sc.add_torus_ring(rc, Vector((0.0, math.sin(ang), math.cos(ang))), 0.11, 0.022, "Mat_UnitBrass", {"prop-weapon_R": 1.0}, major_segs=14, minor_segs=5)
    # GLOWING CELESTIAL SPIRIT ORB suspended inside the Shakujo finial!
    sc.add_faceted_orb(fin_c, 0.165, "Mat_SpiritOrbGlow", {"prop-weapon_R": 1.0}, segs=14, rings=10)

    # 4) Sculpted SPIRAL CONCH SHELL HORN (HORAGAI) slung at waist (hip / prop-sheath_L)!
    hh, _ = get_bone_head_tail(arm, "hip")
    conch_base = hh + Vector((0.46, 0.04, 0.08))
    c_pts = [
        conch_base + Vector((0.0, -0.26, 0.14)),
        conch_base + Vector((0.06, -0.10, 0.06)),
        conch_base + Vector((0.08, 0.10, -0.02)),
        conch_base + Vector((0.05, 0.28, -0.10)),
        conch_base + Vector((0.02, 0.44, -0.18)),
    ]
    c_rads = [0.048, 0.14, 0.22, 0.16, 0.04]
    sc.add_tube(c_pts, c_rads, "Mat_UnitConchShell", [{"hip": 1.0}] * 5, sides=10, ridge_amp=0.16, ridge_freq=5.0, twist=4.2)
    # Brass mouthpiece + braided carrying rope around conch
    sc.add_torus_ring(c_pts[0], Vector((0.0, -1.0, 0.4)), 0.052, 0.018, "Mat_UnitBrass", {"hip": 1.0}, major_segs=10, minor_segs=5)
    sc.add_torus_ring(c_pts[2], Vector((0.0, 1.0, -0.35)), 0.24, 0.022, "Mat_UnitLacquerScarlet", {"hip": 1.0}, major_segs=14, minor_segs=5)

    # 5) FLOATING RADIANT OFUDA PRAYER TALISMANS arcing around back & shoulders (emission.png!)
    pb_h, _ = get_bone_head_tail(arm, "prop-back")
    for oi in range(5):
        ang = math.radians(-70.0 + oi * 35.0)
        o_ctr = pb_h + Vector((math.sin(ang) * 0.92, 0.28 + (1.0 - abs(math.sin(ang))) * 0.28, 0.56 + math.cos(ang) * 0.48))
        o0 = o_ctr + Vector((0.0, 0.0, 0.24))
        o1 = o_ctr + Vector((0.04, 0.06, 0.0))
        o2 = o_ctr + Vector((-0.03, 0.10, -0.26))
        sc.add_ribbon([o0, o1, o2], [0.18, 0.18, 0.17], 0.018, [Vector((math.cos(ang), -math.sin(ang) * 0.3, 0.0))] * 3, "Mat_OfudaRadiant", [{"prop-back": 1.0}] * 3, width_segs=2, wave_amp=0.015)

    # 6) Wide Flowing Ascetic Kimono Sleeves (Spring_Sleeve_L_01..02, Spring_Sleeve_R_01..02)!
    sl_l = add_flowing_sleeve(sc, arm, 1.0, "forearm_L", mat_name="Mat_UnitWashiWhite", trim_mat="Mat_TeamOdoshiLace")
    sl_r = add_flowing_sleeve(sc, arm, -1.0, "forearm_R", mat_name="Mat_UnitWashiWhite", trim_mat="Mat_TeamOdoshiLace")
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Sleeve_L",
            "parent": "forearm_L",
            "points": sl_l,
            "radius": 0.58,
            "blend": 0.78,
            "mat_keywords": ["washiwhite", "odoshi"],
        },
        {
            "prefix": "Spring_Sleeve_R",
            "parent": "forearm_R",
            "points": sl_r,
            "radius": 0.58,
            "blend": 0.78,
            "mat_keywords": ["washiwhite", "odoshi"],
        },
    ]

    _finish_standard_unit(
        asset_name=asset_name,
        armatures=armatures,
        meshes=[mesh],
        team_alpha_map=ta,
        spring_chains_by_arm=[(arm, spring_chains)],
        min_tris=24500,
        max_tris=34500,
        subsurf_overrides={"UesugiYamabushi_Mesh": 1},
    )


# ===========================================================================
# 6. Dispatch & CLI Entrypoint
# ===========================================================================
JOBS = [
    # Part 1: 11 Base Units
    ("unit_villager", remaster_unit_villager),
    ("unit_ashigaru", remaster_unit_ashigaru),
    ("unit_samurai", remaster_unit_samurai),
    ("unit_yumi", remaster_unit_yumi),
    ("unit_cavalry", remaster_unit_cavalry),
    ("unit_shinobi", remaster_unit_shinobi),
    ("unit_sohei", remaster_unit_sohei),
    ("unit_teppo", remaster_unit_teppo),
    ("unit_daimyo", remaster_unit_daimyo),
    ("unit_ozutsu", remaster_unit_ozutsu),
    ("unit_terracotta_warrior", remaster_unit_terracotta_warrior),
    # Part 2: 5 Brand-New Unique Clan Units
    ("unit_oda_tanegashima", remaster_unit_oda_tanegashima),
    ("unit_takeda_akazonae", remaster_unit_takeda_akazonae),
    ("unit_tokugawa_hatamoto", remaster_unit_tokugawa_hatamoto),
    ("unit_iga_jonin", remaster_unit_iga_jonin),
    ("unit_uesugi_yamabushi", remaster_unit_uesugi_yamabushi),
]


def main() -> None:
    only_set: set[str] | None = None
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1 :]
        for idx, arg in enumerate(args):
            if arg == "--only" and idx + 1 < len(args):
                only_set = {x.strip() for x in args[idx + 1].split(",") if x.strip()}

    t_all = time.perf_counter()
    done = 0
    for name, fn in JOBS:
        if only_set and name not in only_set:
            continue
        print(f"\n====================================================================", flush=True)
        print(f" WORKER 3B: REMASTERING {name}", flush=True)
        print(f"====================================================================", flush=True)
        t0 = time.perf_counter()
        fn()
        print(f"[DONE] {name} finished in {time.perf_counter()-t0:.1f}s", flush=True)
        done += 1

    print(f"\n=== WORKER 3B COMPLETE: {done} unit(s) remastered in {time.perf_counter()-t_all:.1f}s ===", flush=True)


if __name__ == "__main__":
    main()
