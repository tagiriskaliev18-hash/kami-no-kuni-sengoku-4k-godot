"""
Stage 3 — Worker 3C: Blender 5.3 AAA Remaster of 21 Assets:
  Part 1 (4 Mythic Yokai):       yokai_oni, yokai_tengu, yokai_kitsune, yokai_kappa
  Part 2 (5 Fauna & Sacred Wolf): animal_amaterasu_wolf, animal_deer, animal_fox, animal_wolf, animal_sheep
  Part 3 (4 Hero Trees):         tree_sakura, tree_maple, tree_bamboo, tree_pine
  Part 4 (3 Resources + 5 Props): res_gold_mine, res_stone_mine, res_berry_bush,
                                  prop_torii_gate, prop_drum_bridge, prop_stone_lantern,
                                  prop_jizo_shrine, prop_chochin_stand

Outputs:
  - godot_remaster/assets/raw_glb/yokai_animals/<name>.glb  (9 GLBs)
  - godot_remaster/assets/raw_glb/nature_props/<name>.glb   (12 GLBs)
  - godot_remaster/assets/textures_4k/<name>/{albedo,normal,orm,comic_mask,emission}.png (2048x2048)

Concurrency:
  Uses atomic lockfile tools/godot_4k_pipeline/.optix_gpu.lock ONLY around Cycles GPU
  baking so all CPU sculpting/subdivision/UV/LOD/GLB export runs 100% in parallel with
  sibling Blender workers on the shared RTX 4060 8 GB GPU.

Usage:
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_yokai_nature.py
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_yokai_nature.py -- --only tree_sakura
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_yokai_nature.py -- --batch part3
"""

from __future__ import annotations

import contextlib
import math
import os
import random
import sys
import time
from pathlib import Path
from typing import Iterator

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import (
    OUT_GLB_ROOT,
    SRC_MODELS_DIR,
    SculptAdder,
    apply_subsurf_and_sculpt,
    bake_4k_textures,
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
    import_reference_glb,
    inject_spring_chains,
    preserve_source_uvs_and_wire_materials,
    set_active_and_select,
    setup_cycles_optix,
)

LOCK_PATH = SCRIPT_DIR / ".optix_gpu.lock"
STALE_LOCK_SECONDS = 300.0
TEX_RES = 2048


# ===========================================================================
# 0. Atomic RTX 4060 OptiX GPU Lockfile + Utility Helpers
# ===========================================================================
@contextlib.contextmanager
def optix_gpu_lock(asset_name: str) -> Iterator[None]:
    """Serialize ONLY Cycles GPU baking across concurrent Blender workers."""
    acquired = False
    t_wait = time.perf_counter()
    last_log = 0.0
    rng = random.Random(os.getpid() ^ int(time.time() * 1000))
    while not acquired:
        try:
            fd = os.open(str(LOCK_PATH), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            try:
                payload = f"pid={os.getpid()} worker=3C asset={asset_name} ts={time.time():.3f}\n"
                os.write(fd, payload.encode("utf-8"))
            finally:
                os.close(fd)
            acquired = True
            waited = time.perf_counter() - t_wait
            if waited > 0.5:
                print(f"[GPU Lock] Acquired for {asset_name} after {waited:.1f}s wait", flush=True)
        except FileExistsError:
            # Check for stale lock > 300s
            try:
                st = LOCK_PATH.stat()
                age = time.time() - st.st_mtime
                if age > STALE_LOCK_SECONDS:
                    print(f"[GPU Lock] Breaking stale lock (age={age:.0f}s > {STALE_LOCK_SECONDS:.0f}s)", flush=True)
                    try:
                        LOCK_PATH.unlink()
                    except FileNotFoundError:
                        pass
                    continue
            except FileNotFoundError:
                continue
            now = time.perf_counter()
            if now - last_log > 10.0:
                print(f"[GPU Lock] Waiting for RTX 4060 lock ({asset_name}, elapsed={now - t_wait:.1f}s)...", flush=True)
                last_log = now
            time.sleep(0.35 + rng.uniform(0.0, 0.20))
    try:
        yield
    finally:
        try:
            LOCK_PATH.unlink()
        except FileNotFoundError:
            pass


def bake_2k_locked(
    asset_name: str,
    meshes: list[bpy.types.Object],
    mat_meta: dict[str, dict],
    resolution: int = TEX_RES,
) -> Path:
    # Populate .001..009 copy aliases so common_aaa.bake_4k_textures's proxy material copies
    # resolve exact bespoke (ink, hatch, sss) values instead of default fallback!
    for orig_name, meta in list(mat_meta.items()):
        for k in range(1, 10):
            alias = f"{orig_name}.{k:03d}"
            if alias not in mat_meta:
                mat_meta[alias] = meta
    with optix_gpu_lock(asset_name):
        setup_cycles_optix(bpy.context.scene)
        return bake_4k_textures(
            asset_name=asset_name,
            meshes=meshes,
            mat_meta=mat_meta,
            resolution=resolution,
            is_team_colored=False,
        )


def _find_mesh(meshes: list[bpy.types.Object], name: str) -> bpy.types.Object:
    for m in meshes:
        if m.name == name:
            return m
    for m in meshes:
        if name.lower() in m.name.lower():
            return m
    return meshes[0]


def _make_procedural_material(
    name: str,
    col_a: tuple[float, float, float],
    col_b: tuple[float, float, float],
    roughness: float = 0.55,
    metallic: float = 0.0,
    noise_scale: float = 12.0,
    z_grad: tuple[float, float] | None = None,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    voronoi: bool = False,
) -> bpy.types.Material:
    """Create a rich UV-independent 3D procedural Cycles material (zero 256px blurriness!)."""
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if not bsdf:
        return mat

    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-860, 140)

    if voronoi:
        tex = nt.nodes.new("ShaderNodeTexVoronoi")
        tex.feature = "F1"
        tex.inputs["Scale"].default_value = noise_scale
        tex.location = (-620, 220)
        nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
        fac_sock = tex.outputs["Distance"]
    else:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = noise_scale
        tex.inputs["Detail"].default_value = 6.0
        tex.inputs["Roughness"].default_value = 0.58
        tex.location = (-620, 220)
        nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
        fac_sock = tex.outputs["Fac"]

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.location = (-300, 220)
    mix.inputs["A"].default_value = (*col_a, 1.0)
    mix.inputs["B"].default_value = (*col_b, 1.0)

    if z_grad is not None:
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        sep.location = (-620, -20)
        nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.clamp = True
        mr.inputs["From Min"].default_value = z_grad[0]
        mr.inputs["From Max"].default_value = z_grad[1]
        mr.location = (-460, -20)
        nt.links.new(sep.outputs["Z"], mr.inputs["Value"])

        comb = nt.nodes.new("ShaderNodeMath")
        comb.operation = "MULTIPLY_ADD"
        comb.inputs[1].default_value = 0.55
        comb.location = (-360, 100)
        nt.links.new(fac_sock, comb.inputs[0])
        nt.links.new(mr.outputs["Result"], comb.inputs[2])
        nt.links.new(comb.outputs["Value"], mix.inputs["Factor"])
    else:
        nt.links.new(fac_sock, mix.inputs["Factor"])

    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def _override_mat_comic_props(
    mat_meta: dict[str, dict],
    rules: list[tuple[list[str], dict[str, float]]],
) -> None:
    """Update ink / hatch / sss weights in mat_meta based on material name keywords."""
    for mname, meta in mat_meta.items():
        ml = mname.lower()
        for kws, vals in rules:
            if any(k in ml for k in kws):
                meta.update(vals)


def _boost_material_emission(
    meshes: list[bpy.types.Object],
    kw_strength: list[tuple[str, float, tuple[float, float, float] | None]],
) -> None:
    """Ensure glowing materials bake crisply into emission.png."""
    visited = set()
    for m in meshes:
        for sl in m.material_slots:
            mat = sl.material
            if not mat or mat.name in visited or not mat.node_tree:
                continue
            visited.add(mat.name)
            ml = mat.name.lower()
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if not bsdf:
                continue
            for kw, strength, col_override in kw_strength:
                if kw.lower() in ml:
                    em_str = bsdf.inputs.get("Emission Strength")
                    em_col = bsdf.inputs.get("Emission Color")
                    if em_str and not em_str.is_linked:
                        em_str.default_value = max(float(em_str.default_value), strength)
                    if col_override is not None and em_col and not em_col.is_linked:
                        em_col.default_value = (*col_override, 1.0)
                    break


def _apply_object_transforms_static(objs: list[bpy.types.Object]) -> None:
    """Bake object location/rotation/scale into vertices on static props/trees so transforms are identity."""
    for o in objs:
        if o.parent is not None:
            o.parent = None
        if o.matrix_world != Matrix.Identity(4):
            o.data.transform(o.matrix_world)
            o.matrix_world = Matrix.Identity(4)
            o.data.update()


def _join_mesh_objects(objs: list[bpy.types.Object], new_name: str) -> bpy.types.Object:
    """Join a list of static mesh objects cleanly into one named object."""
    valid = [o for o in objs if o is not None and o.name in bpy.data.objects]
    assert len(valid) > 0, f"No valid objects to join into {new_name}"
    if len(valid) == 1:
        obj = valid[0]
        obj.name = new_name
        obj.data.name = new_name
        return obj
    set_active_and_select(valid, active=valid[0])
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = new_name
    obj.data.name = new_name
    return obj


def _delete_objects(objs: list[bpy.types.Object]) -> None:
    for o in list(objs):
        if o and o.name in bpy.data.objects:
            me = o.data if o.type == "MESH" else None
            bpy.data.objects.remove(o, do_unlink=True)
            if me and me.users == 0:
                bpy.data.meshes.remove(me)


def _mesh_local_bbox(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    pts = [Vector(c) for c in obj.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def _dominant_vertex_group(obj: bpy.types.Object) -> dict[str, float]:
    """Read the dominant vertex group name(s) used by vertices of a mesh."""
    counts: dict[int, float] = {}
    for v in obj.data.vertices:
        for g in v.groups:
            counts[g.group] = counts.get(g.group, 0.0) + g.weight
    if not counts:
        return {}
    best_idx = max(counts, key=lambda k: counts[k])
    return {obj.vertex_groups[best_idx].name: 1.0}


def _extract_mesh_islands(obj: bpy.types.Object) -> list[tuple[Vector, Vector, int]]:
    """Return list of (world_center, radii_xyz, vert_count) for connected islands of a mesh."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    visited: set[int] = set()
    islands: list[tuple[Vector, Vector, int]] = []
    mw = obj.matrix_world
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        visited.add(v.index)
        pts: list[Vector] = []
        while stack:
            cur = stack.pop()
            pts.append(mw @ cur.co)
            for e in cur.link_edges:
                nb = e.other_vert(cur)
                if nb.index not in visited:
                    visited.add(nb.index)
                    stack.append(nb)
        if not pts:
            continue
        c = sum(pts, Vector((0.0, 0.0, 0.0))) / len(pts)
        rx = max(0.08, (max(p.x for p in pts) - min(p.x for p in pts)) * 0.5)
        ry = max(0.08, (max(p.y for p in pts) - min(p.y for p in pts)) * 0.5)
        rz = max(0.08, (max(p.z for p in pts) - min(p.z for p in pts)) * 0.5)
        islands.append((c, Vector((rx, ry, rz)), len(pts)))
    bm.free()
    islands.sort(key=lambda item: item[2], reverse=True)
    return islands


def apply_spherical_normals(
    mesh_obj: bpy.types.Object,
    cluster_centers: list[Vector],
    blend: float = 0.75,
    up_bias: float = 0.16,
) -> None:
    """
    TZ Section 3.1 Spherical Normal Transfer (Okami / Ghost of Tsushima Volumetric Foliage):
    Computes smooth radial outward normals from each crown cluster center (inverse-distance
    weighted across nearby lobes so cluster seams stay silky smooth), blends 75% spherical
    with 25% geometric normals, and commits via Blender 5.3 mesh.normals_split_custom_set().
    MUST be called AFTER finalize_meshes_and_generate_lods() on ALL 4 LODs!
    """
    me = mesh_obj.data
    n_verts = len(me.vertices)
    n_loops = len(me.loops)
    if n_verts == 0 or n_loops == 0 or not cluster_centers:
        return

    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()

    coords = np.empty(n_verts * 3, dtype=np.float32)
    v_norms = np.empty(n_verts * 3, dtype=np.float32)
    me.vertices.foreach_get("co", coords)
    me.vertices.foreach_get("normal", v_norms)
    coords = coords.reshape((-1, 3))
    v_norms = v_norms.reshape((-1, 3))

    centers = np.array([[c.x, c.y, c.z] for c in cluster_centers], dtype=np.float32)  # (K, 3)

    # Compute smooth inverse-distance-squared weighted spherical center per vertex
    # (prevents sharp normal discontinuities where adjacent crown lobes intersect!)
    diff = coords[:, None, :] - centers[None, :, :]  # (V, K, 3)
    dist2 = np.sum(diff * diff, axis=-1) + 0.08  # (V, K)
    # Emphasize nearest cluster strongly (power -3) while keeping seamless transitions
    inv_w = 1.0 / (dist2 * dist2 * dist2)
    inv_w /= np.sum(inv_w, axis=-1, keepdims=True)
    eff_center = np.einsum("vk,kc->vc", inv_w, centers)  # (V, 3)

    sph = coords - eff_center
    # Subtle upward hemisphere lift for lush sunlit tops & painterly undersides
    sph[:, 2] += up_bias * np.maximum(0.25, np.linalg.norm(sph, axis=-1))
    sph_len = np.linalg.norm(sph, axis=-1, keepdims=True)
    sph = np.where(sph_len > 1e-5, sph / np.maximum(sph_len, 1e-5), np.array([0.0, 0.0, 1.0], dtype=np.float32))

    blended = sph * blend + v_norms * (1.0 - blend)
    b_len = np.linalg.norm(blended, axis=-1, keepdims=True)
    blended = np.where(b_len > 1e-5, blended / np.maximum(b_len, 1e-5), sph)

    loop_vids = np.empty(n_loops, dtype=np.int32)
    me.loops.foreach_get("vertex_index", loop_vids)
    loop_norms = blended[loop_vids]

    me.normals_split_custom_set(loop_norms.tolist())
    me.update()


def _create_empty_mesh_obj(name: str, arm: bpy.types.Object | None = None) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if arm is not None:
        obj.parent = arm
        mod = obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm
    return obj


def _separate_materials_to_new_mesh(
    src_obj: bpy.types.Object,
    target_mat_keywords: list[str],
    new_name: str,
    arm: bpy.types.Object | None,
) -> bpy.types.Object | None:
    """Split polygons matching target_mat_keywords out of src_obj into a new skinned mesh."""
    mat_indices = {
        i
        for i, sl in enumerate(src_obj.material_slots)
        if sl.material and any(kw.lower() in sl.material.name.lower() for kw in target_mat_keywords)
    }
    if not mat_indices:
        return None
    if not any(p.material_index in mat_indices for p in src_obj.data.polygons):
        return None

    set_active_and_select([src_obj], active=src_obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")

    for p in src_obj.data.polygons:
        if p.material_index in mat_indices:
            p.select = True

    before = set(bpy.data.objects)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    after = set(bpy.data.objects) - before
    if not after:
        return None
    new_obj = list(after)[0]
    new_obj.name = new_name
    new_obj.data.name = new_name
    if arm and not any(md.type == "ARMATURE" for md in new_obj.modifiers):
        new_obj.parent = arm
        md = new_obj.modifiers.new(name="Armature", type="ARMATURE")
        md.object = arm
    return new_obj


def _add_organic_puff(
    bm: bmesh.types.BMesh,
    center: Vector,
    radii: Vector,
    mat_idx: int,
    rng: random.Random,
    subdiv: int = 2,
    lobe_amp: float = 0.22,
    flatten_bottom: float = 0.0,
    rot: Euler | None = None,
) -> None:
    """Add a sculpted multi-lobed organic foliage/fleece puff (solid quad/tri cloud volume)."""
    rot_m = rot.to_matrix().to_4x4() if rot else Matrix.Identity(4)
    scale_m = Matrix.Diagonal((radii.x, radii.y, radii.z, 1.0))
    ret = bmesh.ops.create_icosphere(
        bm,
        subdivisions=subdiv,
        radius=1.0,
    )
    verts = ret["verts"]
    ph1 = rng.uniform(0.0, math.tau)
    ph2 = rng.uniform(0.0, math.tau)
    ph3 = rng.uniform(0.0, math.tau)
    for v in verts:
        p = v.co.copy()
        # Multi-frequency organic floral/leafy scalloping
        n1 = math.sin(p.x * 3.8 + ph1) * math.cos(p.y * 3.6 + ph2) * math.sin(p.z * 3.2 + ph3)
        n2 = math.cos((p.x + p.y) * 6.5 + ph2) * math.sin((p.y - p.z) * 5.8 + ph1)
        bump = 1.0 + lobe_amp * (0.68 * n1 + 0.32 * n2)
        p *= bump
        if flatten_bottom > 0.0 and p.z < 0.0:
            p.z *= (1.0 - flatten_bottom)
        v.co = center + (rot_m @ (scale_m @ p))
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True


def _add_hex_crystal(
    bm: bmesh.types.BMesh,
    base: Vector,
    direction: Vector,
    length: float,
    radius: float,
    mat_idx: int,
    sides: int = 6,
    bevel_step: float = 0.22,
) -> None:
    """Build a crisp faceted hexagonal spirit crystal prism with pyramidal tip & base bevel."""
    ax = direction.normalized()
    up = Vector((0.0, 0.0, 1.0)) if abs(ax.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    u = ax.cross(up).normalized()
    v = ax.cross(u).normalized()

    z_fracs = [0.0, 0.14, 0.76, 1.0 - bevel_step * 0.5]
    r_mults = [0.88, 1.04, 0.94, 0.52]
    rings = []
    for zf, rm in zip(z_fracs, r_mults):
        c = base + ax * (length * zf)
        ring = []
        for s in range(sides):
            ang = math.tau * s / sides
            # Subtle natural crystal facet asymmetry
            asym = 1.0 + 0.08 * math.cos(ang * 2.0 + 0.5)
            pos = c + (u * math.cos(ang) + v * math.sin(ang)) * (radius * rm * asym)
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            try:
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.material_index = mat_idx
                f.smooth = False
            except ValueError:
                pass

    tip = bm.verts.new(base + ax * length)
    bot = bm.verts.new(base - ax * (length * 0.05))
    for s in range(sides):
        sn = (s + 1) % sides
        try:
            ft = bm.faces.new((rings[-1][s], rings[-1][sn], tip))
            ft.material_index = mat_idx
            ft.smooth = False
        except ValueError:
            pass
        try:
            fb = bm.faces.new((rings[0][sn], rings[0][s], bot))
            fb.material_index = mat_idx
            fb.smooth = False
        except ValueError:
            pass


def _add_leaf_blade_fan(
    bm: bmesh.types.BMesh,
    origin: Vector,
    forward: Vector,
    up_hint: Vector,
    mat_idx: int,
    num_blades: int = 5,
    blade_len: float = 0.58,
    blade_w: float = 0.075,
    spread_deg: float = 68.0,
    droop: float = 0.24,
) -> None:
    """Build a solid 3D V-creased sculpted fan of pointed bamboo/foliage blades (zero flat alpha cards!)."""
    fwd = forward.normalized()
    side = fwd.cross(up_hint)
    if side.length < 1e-4:
        side = fwd.cross(Vector((1.0, 0.0, 0.0)))
    side.normalize()
    up = side.cross(fwd).normalized()

    for bi in range(num_blades):
        frac = (bi / max(1, num_blades - 1)) * 2.0 - 1.0 if num_blades > 1 else 0.0
        yaw = math.radians(frac * spread_deg * 0.5)
        b_dir = (fwd * math.cos(yaw) + side * math.sin(yaw)).normalized()
        b_side = up.cross(b_dir).normalized()
        b_len = blade_len * (1.0 - 0.22 * abs(frac))
        b_w = blade_w * (1.0 - 0.14 * abs(frac))

        # 4 cross-sections along blade length with solid triangular/diamond prism thickness
        segs = 4
        t_vals = [0.0, 0.30, 0.68, 1.0]
        w_vals = [0.28, 1.00, 0.72, 0.0]
        th_vals = [0.012, 0.014, 0.010, 0.002]

        rings = []
        for ti, wf, th in zip(t_vals, w_vals, th_vals):
            p = origin + b_dir * (b_len * ti) - Vector((0.0, 0.0, droop * b_len * (ti * ti)))
            if wf <= 1e-4:
                rings.append([bm.verts.new(p)])
            else:
                vl = bm.verts.new(p - b_side * (b_w * wf))
                vt = bm.verts.new(p + up * th)
                vr = bm.verts.new(p + b_side * (b_w * wf))
                vb = bm.verts.new(p - up * (th * 0.7))
                rings.append([vl, vt, vr, vb])

        for ri in range(len(rings) - 2):
            r0, r1 = rings[ri], rings[ri + 1]
            for s in range(4):
                sn = (s + 1) % 4
                try:
                    f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                    f.material_index = mat_idx
                    f.smooth = True
                except ValueError:
                    pass
        # Tip pyramid
        tip_v = rings[-1][0]
        r_last = rings[-2]
        for s in range(4):
            sn = (s + 1) % 4
            try:
                f = bm.faces.new((r_last[s], r_last[sn], tip_v))
                f.material_index = mat_idx
                f.smooth = True
            except ValueError:
                pass


def _standard_finish_pipeline(
    asset_name: str,
    subdir: str,
    arm: bpy.types.Object | None,
    meshes: list[bpy.types.Object],
    target_min_tris: int,
    target_max_tris: int,
    disp_strength: float = 0.0040,
    subsurf_overrides: dict[str, int] | None = None,
    spring_chains: list[dict] | None = None,
    mat_comic_rules: list[tuple[list[str], dict[str, float]]] | None = None,
    emission_boosts: list[tuple[str, float, tuple[float, float, float] | None]] | None = None,
    spherical_canopy_map: dict[str, list[Vector]] | None = None,
    asset_scale: float = 1.0,
    lod_ratios: tuple[float, float, float] = (0.45, 0.18, 0.045),
    min_lod3_tris: int = 160,
    skip_subsurf_disp: bool = False,
) -> None:
    """Unified AAA pipeline: preserve UVSource -> quadify -> subsurf+sculpt -> spring -> UVMap -> 2K GPU bake -> LODs -> spherical normals -> GLB."""
    out_glb = OUT_GLB_ROOT / subdir / f"{asset_name}.glb"

    preserve_source_uvs_and_wire_materials(meshes)
    if not skip_subsurf_disp:
        convert_tris_to_quads(meshes)
        apply_subsurf_and_sculpt(
            meshes,
            target_min_tris=target_min_tris,
            target_max_tris=target_max_tris,
            disp_strength=disp_strength,
            subsurf_levels_override=subsurf_overrides,
        )
    else:
        # Calibrate triangle budget directly if geometry was sculpted at target resolution already
        total_tris = sum(get_mesh_tri_count(m) for m in meshes)
        target_mid = int(0.5 * (target_min_tris + target_max_tris))
        if total_tris > target_max_tris:
            ratio = target_mid / float(total_tris)
            for m in meshes:
                if get_mesh_tri_count(m) < 2000:
                    continue
                set_active_and_select([m], active=m)
                dec = m.modifiers.new(name="AAA_Calibrate", type="DECIMATE")
                dec.decimate_type = "COLLAPSE"
                dec.ratio = max(0.30, min(0.98, ratio))
                dec.use_collapse_triangulate = True
                bpy.ops.object.modifier_apply(modifier=dec.name)
                m.data.polygons.foreach_set("use_smooth", [True] * len(m.data.polygons))
        elif total_tris < target_min_tris:
            apply_subsurf_and_sculpt(
                meshes,
                target_min_tris=target_min_tris,
                target_max_tris=target_max_tris,
                disp_strength=disp_strength,
                subsurf_levels_override=subsurf_overrides,
            )

    if arm is not None and spring_chains:
        inject_spring_chains(arm, meshes, spring_chains)

    build_unified_uv_atlas(meshes, angle_deg=76.0, margin=0.0015)

    if emission_boosts:
        _boost_material_emission(meshes, emission_boosts)

    mat_meta = enhance_materials_for_baking(meshes, asset_scale=asset_scale)
    if mat_comic_rules:
        _override_mat_comic_props(mat_meta, mat_comic_rules)

    tex_dir = bake_2k_locked(asset_name, meshes, mat_meta, resolution=TEX_RES)
    export_mat = build_aaa_export_material(asset_name, tex_dir, preview_size=512)
    lod_groups = finalize_meshes_and_generate_lods(
        meshes,
        export_mat,
        lod_ratios=lod_ratios,
        min_lod3_tris=min_lod3_tris,
    )

    # Apply TZ Section 3.1 Spherical Custom Split Normals on ALL 4 LODs of canopy meshes!
    if spherical_canopy_map:
        for base_name, centers in spherical_canopy_map.items():
            if base_name in lod_groups and centers:
                for lod_obj in lod_groups[base_name]:
                    apply_spherical_normals(lod_obj, centers, blend=0.75, up_bias=0.16)
                print(
                    f"[Spherical Normals] Applied across 4 LODs of {base_name} ({len(centers)} clusters)",
                    flush=True,
                )

    export_aaa_glb(arm, out_glb)


# ===========================================================================
# PART 1: 4 MYTHIC YOKAI (30k-45k tris LOD0, 2048x2048, Spring_* + all NLA)
# ===========================================================================

def remaster_yokai_oni() -> None:
    asset_name = "yokai_oni"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    details = _find_mesh(meshes, "Yokai_Oni_Details")

    # Procedural materials for razor-sharp new sculpt additions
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
    h_spine2, t_spine2 = get_bone_head_tail(arm, "Spine2")
    h_weap, t_weap = get_bone_head_tail(arm, "Weapon")

    # 1. Jagged spiraled twin Oni horns + tusk fangs
    for side in (-1.0, 1.0):
        hp0 = h_head + Vector((side * 0.11, -0.08, 0.19))
        hp1 = hp0 + Vector((side * 0.09, -0.07, 0.15))
        hp2 = hp1 + Vector((side * 0.10, -0.02, 0.17))
        hp3 = hp2 + Vector((side * 0.03, 0.06, 0.16))
        sc.add_tube([hp0, hp1, hp2, hp3], [0.055, 0.042, 0.026, 0.007], "Mat_OniHornSculpt", [{"Head": 1.0}] * 4, sides=10, ridge_amp=0.16, ridge_freq=6.0, twist=2.2 * side)
        # Secondary brow ridge hornlet
        bh0 = h_head + Vector((side * 0.16, -0.05, 0.14))
        bh1 = bh0 + Vector((side * 0.10, -0.02, 0.09))
        sc.add_tube([bh0, bh1], [0.028, 0.006], "Mat_OniHornSculpt", [{"Head": 1.0}] * 2, sides=8)
        # Upward-jutting lower Oni tusks on Jaw
        t0 = h_jaw + Vector((side * 0.065, -0.07, -0.01))
        t1 = t0 + Vector((side * 0.018, -0.025, 0.065))
        sc.add_tube([t0, t1], [0.020, 0.004], "Mat_OniHornSculpt", [{"Jaw": 1.0}] * 2, sides=6)

    # 2. Wild flowing sumi-e flame mane sweeping down back of Head (driven by Spring_Hair_01..03!)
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

    # 3. Heavy iron-studded Kanabo war club bands, pyramidal iron studs & glowing ember cracks
    w_dir = Vector((0.0, -0.94, 0.34)).normalized()
    w_u = Vector((1.0, 0.0, 0.0))
    w_v = w_dir.cross(w_u).normalized()
    for ring_i in range(6):
        dist = 0.35 + ring_i * 0.22
        rc = h_weap + w_dir * dist
        rr = 0.075 + ring_i * 0.012
        sc.add_torus_ring(rc, w_dir, rr, 0.016, "Mat_KanaboSteelSculpt", [{"Weapon": 1.0}], major_segs=16, minor_segs=6)
        # 8 sharp iron studs per ring
        for si in range(8):
            ang = math.tau * si / 8.0 + ring_i * 0.39
            r_dir = (w_u * math.cos(ang) + w_v * math.sin(ang)).normalized()
            sb = rc + r_dir * rr
            st = sb + r_dir * 0.055
            sc.add_tube([sb, st], [0.022, 0.004], "Mat_KanaboSteelSculpt", [{"Weapon": 1.0}] * 2, sides=6)
    # Glowing ember fissure ribs along Kanabo head
    for ei in range(4):
        ang = math.tau * ei / 4.0 + 0.2
        r_dir = (w_u * math.cos(ang) + w_v * math.sin(ang)).normalized()
        ep = [h_weap + w_dir * (0.55 + k * 0.25) + r_dir * (0.088 + k * 0.016) for k in range(4)]
        sc.add_tube(ep, [0.010, 0.014, 0.014, 0.006], "Mat_KanaboEmberSculpt", [{"Weapon": 1.0}] * 4, sides=5)

    # 4. Giant Juzu prayer beads around chest + Tiger-pelt loincloth tassels on Pelvis
    for bi in range(12):
        ang = math.tau * bi / 12.0
        bc = h_spine2 + Vector((math.cos(ang) * 0.34, math.sin(ang) * 0.24 - 0.06, 0.12 - abs(math.cos(ang)) * 0.06))
        sc.add_faceted_orb(bc, 0.048, "Mat_OniGoldSculpt" if bi % 3 == 0 else "Mat_JuzuWood_V2", {"Spine2": 1.0}, segs=10, rings=8)

    for side in (-1.0, 1.0):
        # Layered tiger-pelt hip drapes & crimson cord tassels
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


def remaster_yokai_tengu() -> None:
    asset_name = "yokai_tengu"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    details = _find_mesh(meshes, "Yokai_Tengu_Details")

    # Separate raven wings into dedicated Yokai_Tengu_Wings mesh so Godot post-importer auto-enables SSS!
    wings_obj = _separate_materials_to_new_mesh(details, ["feather"], "Yokai_Tengu_Wings", arm)
    if wings_obj is None:
        wings_obj = _create_empty_mesh_obj("Yokai_Tengu_Wings", arm)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    _make_procedural_material("Mat_TenguFeatherSculpt", (0.05, 0.06, 0.10), (0.18, 0.20, 0.30), roughness=0.42, metallic=0.14, noise_scale=28.0)
    _make_procedural_material("Mat_TenguFeatherTip", (0.14, 0.14, 0.24), (0.34, 0.22, 0.28), roughness=0.38, metallic=0.18, noise_scale=24.0)
    _make_procedural_material("Mat_HaUchiwaSculpt", (0.58, 0.08, 0.07), (0.86, 0.16, 0.10), roughness=0.45, noise_scale=18.0)
    _make_procedural_material("Mat_TenguGoldSculpt", (0.86, 0.64, 0.16), (1.0, 0.82, 0.26), roughness=0.20, metallic=0.92, noise_scale=24.0)
    _make_procedural_material("Mat_TenguTailPlume", (0.10, 0.06, 0.10), (0.62, 0.09, 0.08), roughness=0.48, noise_scale=20.0)

    # 1. Lush 3-tier layered sculpted raven feather wings on Yokai_Tengu_Wings!
    scw = SculptAdder(wings_obj)
    for side, pref in ((1.0, "Wing_L"), (-1.0, "Wing_R")):
        w1h, w1t = get_bone_head_tail(arm, f"{pref}1")
        w2h, w2t = get_bone_head_tail(arm, f"{pref}2")
        w3h, w3t = get_bone_head_tail(arm, f"{pref}3")
        wing_spine = [w1h, w1t, w2t, w3t]
        wing_ws = [{f"{pref}1": 1.0}, {f"{pref}1": 0.5, f"{pref}2": 0.5}, {f"{pref}2": 0.5, f"{pref}3": 0.5}, {f"{pref}3": 1.0}]
        # Sculpted leading-edge wing bone ridge
        scw.add_tube(wing_spine, [0.055, 0.048, 0.036, 0.016], "Mat_TenguFeatherSculpt", wing_ws, sides=8)

        # Tier A: 11 long sweeping Primary & Secondary flight feathers
        for fi in range(11):
            t = fi / 10.0
            if t < 0.35:
                base = w1h.lerp(w1t, t / 0.35)
                fw = {f"{pref}1": 1.0}
            elif t < 0.70:
                base = w2h.lerp(w2t, (t - 0.35) / 0.35)
                fw = {f"{pref}2": 1.0}
            else:
                base = w3h.lerp(w3t, (t - 0.70) / 0.30)
                fw = {f"{pref}3": 1.0}
            f_len = 0.56 + 0.36 * math.sin(t * math.pi * 0.85 + 0.25)
            out_dir = Vector((side * (0.38 + t * 0.52), 0.34 - t * 0.10, -0.78 + t * 0.22)).normalized()
            f_pts = [
                base,
                base + out_dir * (f_len * 0.36) + Vector((0.0, 0.04, 0.03)),
                base + out_dir * (f_len * 0.74) + Vector((0.0, 0.06, 0.01)),
                base + out_dir * f_len + Vector((side * 0.04, 0.03, -0.02)),
            ]
            f_side = Vector((side * 0.5, 0.85, 0.1)).normalized()
            mat_f = "Mat_TenguFeatherTip" if fi >= 7 else "Mat_TenguFeatherSculpt"
            scw.add_ribbon(f_pts, [0.08, 0.115, 0.092, 0.018], 0.014, [f_side] * 4, mat_f, [fw] * 4, width_segs=3, wave_amp=0.008)

        # Tier B: 9 overlapping mid-covert feathers for lush AAA wing thickness
        for ci in range(9):
            t = ci / 8.0
            base = w1h.lerp(w3h, t) + Vector((0.0, -0.02, 0.02))
            fw = {f"{pref}1": 1.0} if t < 0.4 else ({f"{pref}2": 1.0} if t < 0.75 else {f"{pref}3": 1.0})
            c_len = 0.30 + 0.14 * math.sin(t * math.pi)
            c_dir = Vector((side * (0.28 + t * 0.45), 0.38, -0.75)).normalized()
            c_pts = [base, base + c_dir * (c_len * 0.55), base + c_dir * c_len]
            scw.add_ribbon(c_pts, [0.065, 0.088, 0.020], 0.012, [Vector((side * 0.6, 0.8, 0.0))] * 3, "Mat_TenguFeatherSculpt", [fw] * 3, width_segs=2, wave_amp=0.006)

    scw.commit()

    # 2. Sculpted Ha-Uchiwa feathered gale fan + Yamabushi tail plumes (Spring_Tail_01..03) on Yokai_Tengu_Details
    scd = SculptAdder(details)
    h_fan, t_fan = get_bone_head_tail(arm, "Fan")
    f_fwd = Vector((-0.22, -0.92, 0.32)).normalized()
    f_right = Vector((0.92, -0.22, 0.0)).normalized()
    # 7 radiating feather-leaf lobes of the Ha-Uchiwa fan
    for li in range(7):
        ang = math.radians((li - 3) * 20.0)
        ldir = (f_fwd * math.cos(ang) + f_right * math.sin(ang)).normalized()
        l_len = 0.42 - abs(li - 3) * 0.04
        l_pts = [h_fan + f_fwd * 0.08, h_fan + ldir * (l_len * 0.55), h_fan + ldir * l_len]
        scd.add_ribbon(l_pts, [0.05, 0.105, 0.024], 0.012, [f_right] * 3, "Mat_HaUchiwaSculpt", [{"Fan": 1.0}] * 3, width_segs=3, wave_amp=0.006)
    scd.add_faceted_orb(h_fan + f_fwd * 0.14, 0.048, "Mat_TenguGoldSculpt", {"Fan": 1.0}, segs=12, rings=8)

    # Flowing sculpted raven-tail / yamabushi coat-tail plumes behind Pelvis (driven by Spring_Tail_01..03!)
    h_pelvis, _ = get_bone_head_tail(arm, "Pelvis")
    for ti in range(5):
        frac = (ti - 2) * 0.09
        t_pts = [
            h_pelvis + Vector((frac * 0.7, 0.12, -0.02)),
            h_pelvis + Vector((frac * 1.1, 0.28, -0.24)),
            h_pelvis + Vector((frac * 1.4, 0.46, -0.48)),
            h_pelvis + Vector((frac * 1.5, 0.62, -0.72)),
        ]
        scd.add_ribbon(t_pts, [0.085, 0.11, 0.085, 0.018], 0.016, [Vector((1.0, 0.0, 0.0))] * 4, "Mat_TenguTailPlume", [{"Pelvis": 1.0}] * 4, width_segs=3, wave_amp=0.012)

    # Gilded tokin crown headband ornament on Head
    h_head, _ = get_bone_head_tail(arm, "Head")
    scd.add_torus_ring(h_head + Vector((0.0, -0.06, 0.14)), Vector((0.0, -0.5, 0.86)), 0.055, 0.016, "Mat_TenguGoldSculpt", {"Head": 1.0}, major_segs=16, minor_segs=6)
    scd.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tail",
            "parent": "Pelvis",
            "points": [
                h_pelvis + Vector((0.0, 0.14, -0.04)),
                h_pelvis + Vector((0.0, 0.30, -0.26)),
                h_pelvis + Vector((0.0, 0.46, -0.48)),
                h_pelvis + Vector((0.0, 0.64, -0.74)),
            ],
            "radius": 0.38,
            "blend": 0.82,
            "mat_keywords": ["tail", "plume", "crimson", "feather"],
        },
        {
            "prefix": "Spring_Hair",
            "parent": "Head",
            "points": [
                h_head + Vector((0.0, 0.10, 0.08)),
                h_head + Vector((0.0, 0.22, -0.10)),
                h_head + Vector((0.0, 0.30, -0.32)),
            ],
            "radius": 0.30,
            "blend": 0.72,
            "mat_keywords": ["hair"],
        },
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=32000,
        target_max_tris=42000,
        disp_strength=0.0036,
        spring_chains=spring_chains,
        emission_boosts=[("eyeamber", 3.8, None)],
        mat_comic_rules=[
            (["feather", "hauchiwa", "wing"], {"ink": 0.74, "hatch": 0.36, "sss": 0.94}),
            (["ofuda", "white"], {"ink": 0.78, "hatch": 0.40, "sss": 0.76}),
            (["skin"], {"ink": 0.82, "hatch": 0.50, "sss": 0.64}),
            (["gold"], {"ink": 0.86, "hatch": 0.38, "sss": 0.04}),
            (["eye"], {"ink": 0.25, "hatch": 0.05, "sss": 0.90}),
        ],
    )


def remaster_yokai_kitsune() -> None:
    asset_name = "yokai_kitsune"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    mesh = meshes[0]

    _make_procedural_material("Mat_KitsunePlumeWhite", (0.94, 0.91, 0.84), (1.0, 0.98, 0.94), roughness=0.58, noise_scale=18.0)
    _make_procedural_material("Mat_KitsuneTipCrimson", (0.86, 0.14, 0.10), (1.0, 0.42, 0.16), roughness=0.48, noise_scale=20.0)
    _make_procedural_material("Mat_KitsunebiFlameSculpt", (0.28, 0.94, 1.0), (1.0, 0.94, 0.58), roughness=0.12, emission=(0.42, 0.95, 1.0), emission_strength=3.6)
    _make_procedural_material("Mat_KitsuneGoldSculpt", (0.90, 0.68, 0.18), (1.0, 0.86, 0.32), roughness=0.20, metallic=0.92, noise_scale=24.0)

    sc = SculptAdder(mesh)

    # 1. Lush sculpted curved fur plumes on ALL 9 tails (Tail0..Tail8)!
    for ti in range(9):
        ba, bb = f"Tail{ti}_A", f"Tail{ti}_B"
        if ba not in arm.data.bones or bb not in arm.data.bones:
            continue
        ha, ta = get_bone_head_tail(arm, ba)
        hb, tb = get_bone_head_tail(arm, bb)
        t_dir = (tb - hb).normalized()
        ext1 = tb + t_dir * 0.26 + Vector((0.0, 0.08, 0.14))
        ext2 = ext1 + t_dir * 0.24 + Vector((0.0, 0.12, 0.06))
        # Sweeping sculpted fur crest along each tail's dorsal spine
        sc.add_tube(
            [ha.lerp(ta, 0.4), ta, tb, ext1, ext2],
            [0.085, 0.125, 0.105, 0.068, 0.014],
            "Mat_KitsunePlumeWhite" if ti % 2 == 0 else "Mat_KitsuneTipCrimson",
            [{ba: 1.0}, {ba: 0.4, bb: 0.6}, {bb: 1.0}, {bb: 1.0}, {bb: 1.0}],
            sides=8,
            ridge_amp=0.18,
            ridge_freq=5.0,
            twist=1.4,
        )
        # Sculpted flanking wispy fur tufts
        side_v = t_dir.cross(Vector((0.0, 0.0, 1.0)))
        if side_v.length < 1e-4:
            side_v = Vector((1.0, 0.0, 0.0))
        side_v.normalize()
        for sgn in (-1.0, 1.0):
            tuft_pts = [
                hb + side_v * (sgn * 0.08),
                hb.lerp(tb, 0.65) + side_v * (sgn * 0.14) + Vector((0.0, 0.04, 0.06)),
                ext1 + side_v * (sgn * 0.06),
            ]
            sc.add_ribbon(tuft_pts, [0.06, 0.08, 0.015], 0.016, [Vector((0.0, 0.0, 1.0))] * 3, "Mat_KitsuneTipCrimson", [{bb: 1.0}] * 3, width_segs=2, wave_amp=0.010)

    # 2. Orbiting glowing Kitsunebi foxfire spirit orbs with sculpted curling flame tongues (Orb0..Orb4)!
    for oi in range(5):
        ob = f"Orb{oi}"
        if ob not in arm.data.bones:
            continue
        oh, ot = get_bone_head_tail(arm, ob)
        oc = (oh + ot) * 0.5
        sc.add_faceted_orb(oc, 0.105, "Mat_KitsunebiCore", {ob: 1.0}, segs=14, rings=10, fluting=0.08)
        # 3 curling celestial spirit-fire wisps rising from each orb
        for wi in range(3):
            ang = math.tau * wi / 3.0 + oi * 0.7
            rx, ry = math.cos(ang), math.sin(ang)
            w_pts = [
                oc + Vector((rx * 0.07, ry * 0.07, -0.02)),
                oc + Vector((rx * 0.12, ry * 0.12, 0.10)),
                oc + Vector((-ry * 0.08, rx * 0.08, 0.24)),
                oc + Vector((rx * 0.03, ry * 0.03, 0.36)),
            ]
            sc.add_ribbon(w_pts, [0.042, 0.052, 0.030, 0.008], 0.010, [Vector((-ry, rx, 0.0))] * 4, "Mat_KitsunebiFlameSculpt", [{ob: 1.0}] * 4, width_segs=2, wave_amp=0.008)

    # 3. Sculpted celestial neck ruff & sacred collar bells
    h_neck, t_neck = get_bone_head_tail(arm, "Neck")
    for ri in range(10):
        ang = math.tau * ri / 10.0
        r0 = h_neck + Vector((math.cos(ang) * 0.17, math.sin(ang) * 0.14, 0.04))
        r1 = r0 + Vector((math.cos(ang) * 0.12, math.sin(ang) * 0.10 + 0.06, -0.10))
        r2 = r1 + Vector((math.cos(ang) * 0.06, math.sin(ang) * 0.06 + 0.05, -0.12))
        sc.add_ribbon([r0, r1, r2], [0.07, 0.09, 0.018], 0.018, [Vector((-math.sin(ang), math.cos(ang), 0.0))] * 3, "Mat_KitsunePlumeWhite", [{"Neck": 0.6, "Spine2": 0.4}] * 3, width_segs=2, wave_amp=0.008)
    sc.add_faceted_orb(h_neck + Vector((0.0, -0.18, -0.06)), 0.052, "Mat_KitsuneGoldSculpt", {"Neck": 1.0}, segs=12, rings=8)

    sc.commit()

    # Spring_Tail_C/L/R_01..03 + scarf tassels!
    def _tail_chain(prefix: str, parent_b: str, side_bias: float) -> dict:
        hb, tb = get_bone_head_tail(arm, parent_b)
        d = (tb - hb).normalized()
        p0 = hb.lerp(tb, 0.5)
        p1 = tb
        p2 = tb + d * 0.28 + Vector((side_bias * 0.08, 0.08, 0.12))
        p3 = p2 + d * 0.28 + Vector((side_bias * 0.10, 0.12, 0.04))
        return {
            "prefix": prefix,
            "parent": parent_b,
            "points": [p0, p1, p2, p3],
            "radius": 0.48,
            "blend": 0.80,
            "mat_keywords": ["tail", "plume", "tip", "shimenawa"],
        }

    spring_chains = [
        _tail_chain("Spring_Tail_C", "Tail4_B", 0.0),
        _tail_chain("Spring_Tail_L", "Tail7_B", 1.0),
        _tail_chain("Spring_Tail_R", "Tail1_B", -1.0),
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=34000,
        target_max_tris=44000,
        disp_strength=0.0036,
        spring_chains=spring_chains,
        emission_boosts=[("kitsunebicore", 3.8, None), ("kitsunebiaura", 3.0, None), ("kitsunebiflame", 3.6, None), ("eyeamber", 3.6, None), ("jade", 1.8, None)],
        mat_comic_rules=[
            (["kitsunebi", "eye"], {"ink": 0.22, "hatch": 0.04, "sss": 0.94}),
            (["fur", "plume", "tip"], {"ink": 0.80, "hatch": 0.48, "sss": 0.56}),
            (["shide", "brocade", "ear"], {"ink": 0.76, "hatch": 0.40, "sss": 0.80}),
            (["brass", "gold"], {"ink": 0.88, "hatch": 0.36, "sss": 0.04}),
        ],
    )


def remaster_yokai_kappa() -> None:
    asset_name = "yokai_kappa"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    mesh = meshes[0]

    _make_procedural_material("Mat_KappaHexPlate", (0.14, 0.28, 0.12), (0.30, 0.46, 0.20), roughness=0.44, noise_scale=18.0, voronoi=True)
    _make_procedural_material("Mat_KappaSaraWater", (0.10, 0.92, 0.88), (0.52, 1.0, 0.98), roughness=0.06, emission=(0.16, 1.0, 0.94), emission_strength=3.4)
    _make_procedural_material("Mat_KappaGoldRim", (0.86, 0.66, 0.18), (0.98, 0.82, 0.30), roughness=0.24, metallic=0.88, noise_scale=22.0)
    _make_procedural_material("Mat_KappaClawSculpt", (0.82, 0.78, 0.64), (0.56, 0.50, 0.38), roughness=0.36, noise_scale=20.0)
    _make_procedural_material("Mat_KappaWebSkin", (0.16, 0.42, 0.24), (0.26, 0.58, 0.32), roughness=0.38, noise_scale=20.0)
    _make_procedural_material("Mat_KappaHairSculpt", (0.04, 0.10, 0.08), (0.09, 0.22, 0.16), roughness=0.34, noise_scale=24.0)

    sc = SculptAdder(mesh)
    h_spine, t_spine = get_bone_head_tail(arm, "Spine1")
    h_head, t_head = get_bone_head_tail(arm, "Head")
    h_tail, t_tail = get_bone_head_tail(arm, "Tail")
    h_ward, t_ward = get_bone_head_tail(arm, "WardHip")

    # 1. Sculpted hexagonal turtle carapace scutes across the back (Spine1)
    shell_c = h_spine.lerp(t_spine, 0.50) + Vector((0.0, 0.26, -0.02))
    # Central vertebral hex scutes + flanking costal hex scutes
    scute_coords = [
        (0.0, 0.08, 0.19, 0.16, 0.14),
        (0.0, 0.10, 0.02, 0.18, 0.16),
        (0.0, 0.08, -0.15, 0.16, 0.14),
        (-0.19, 0.02, 0.11, 0.14, 0.13),
        (0.19, 0.02, 0.11, 0.14, 0.13),
        (-0.20, 0.02, -0.07, 0.14, 0.13),
        (0.20, 0.02, -0.07, 0.14, 0.13),
    ]
    for sx, sy, sz, sw, sh in scute_coords:
        c = shell_c + Vector((sx, sy, sz))
        n = Vector((sx * 1.4, 0.85, sz * 0.9)).normalized()
        sc.add_armor_plate(c, n, Vector((1.0, 0.0, 0.0)), sw, sh, 0.026, 0.028, "Mat_KappaHexPlate", {"Spine1": 1.0}, segs_u=4, segs_v=4)
    # Ornate carapace rim torus with golden studs
    sc.add_torus_ring(shell_c + Vector((0.0, -0.06, 0.0)), Vector((0.0, 1.0, 0.0)), 0.34, 0.024, "Mat_KappaGoldRim", {"Spine1": 1.0}, major_segs=28, minor_segs=6, wave_amp=0.008, wave_freq=10)

    # 2. Glowing aqua water dish (sara) on crown of Head + concentric water ripples + wet fringe hair
    sara_c = t_head + Vector((0.0, 0.01, 0.10))
    sc.add_torus_ring(sara_c, Vector((0.0, 0.0, 1.0)), 0.135, 0.022, "Mat_KappaGoldRim", {"Head": 1.0}, major_segs=24, minor_segs=6)
    sc.add_torus_ring(sara_c + Vector((0.0, 0.0, 0.008)), Vector((0.0, 0.0, 1.0)), 0.088, 0.012, "Mat_KappaSaraWater", {"Head": 1.0}, major_segs=20, minor_segs=6)
    sc.add_torus_ring(sara_c + Vector((0.0, 0.0, 0.012)), Vector((0.0, 0.0, 1.0)), 0.042, 0.010, "Mat_KappaSaraWater", {"Head": 1.0}, major_segs=16, minor_segs=6)
    sc.add_faceted_orb(sara_c + Vector((0.0, 0.0, 0.016)), 0.026, "Mat_KappaSaraWater", {"Head": 1.0}, segs=10, rings=6)

    # Fringed wet bowl-cut hair locks ringing the sara dish
    for hi in range(14):
        ang = math.tau * hi / 14.0
        # Leave small opening right above eyes in front (-Y)
        if abs(ang - math.pi * 1.5) < 0.42:
            continue
        rdir = Vector((math.cos(ang), math.sin(ang), 0.0))
        h0 = sara_c + rdir * 0.135 + Vector((0.0, 0.0, -0.01))
        h1 = h0 + rdir * 0.055 + Vector((0.0, 0.0, -0.09))
        h2 = h1 + rdir * 0.035 + Vector((0.0, 0.0, -0.11))
        sc.add_ribbon([h0, h1, h2], [0.048, 0.056, 0.012], 0.012, [Vector((-rdir.y, rdir.x, 0.0))] * 3, "Mat_KappaHairSculpt", [{"Head": 1.0}] * 3, width_segs=2, wave_amp=0.006)

    # 3. Sculpted webbed river claws on HandL & HandR
    for side, hb_name in ((1.0, "HandL"), (-1.0, "HandR")):
        hh, ht = get_bone_head_tail(arm, hb_name)
        fdir = (ht - hh).normalized()
        sdir = Vector((side, 0.0, 0.0))
        for ci in range(4):
            off = (ci - 1.5) * 0.036
            c0 = ht + sdir * off
            c1 = c0 + fdir * 0.075 + Vector((0.0, 0.0, -0.015))
            c2 = c1 + fdir * 0.055 + Vector((0.0, 0.0, -0.045))
            sc.add_tube([c0, c1, c2], [0.016, 0.011, 0.003], "Mat_KappaClawSculpt", [{hb_name: 1.0}] * 3, sides=6)
            if ci < 3:
                # Webbed fin membrane between fingers
                w0 = c0 + sdir * 0.018
                w1 = c1 + sdir * 0.018
                sc.add_ribbon([w0, w1], [0.036, 0.032], 0.006, [sdir] * 2, "Mat_KappaWebSkin", [{hb_name: 1.0}] * 2, width_segs=2)

    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Hair",
            "parent": "Head",
            "points": [
                sara_c + Vector((0.0, 0.14, -0.02)),
                sara_c + Vector((0.0, 0.19, -0.12)),
                sara_c + Vector((0.0, 0.22, -0.22)),
            ],
            "radius": 0.26,
            "blend": 0.72,
            "mat_keywords": ["hair"],
        },
        {
            "prefix": "Spring_Tail",
            "parent": "Tail",
            "points": [
                h_tail,
                t_tail,
                t_tail + Vector((0.0, 0.14, -0.06)),
            ],
            "radius": 0.22,
            "blend": 0.75,
            "mat_keywords": ["skin", "reed", "skirt"],
        },
        {
            "prefix": "Spring_Tassel",
            "parent": "WardHip",
            "points": [
                h_ward,
                h_ward + Vector((0.0, 0.04, -0.16)),
                h_ward + Vector((0.0, 0.08, -0.34)),
            ],
            "radius": 0.24,
            "blend": 0.78,
            "mat_keywords": ["ofuda", "ward", "reed", "rope"],
        },
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=30000,
        target_max_tris=38000,
        disp_strength=0.0038,
        spring_chains=spring_chains,
        emission_boosts=[("water", 3.4, (0.14, 1.0, 0.94)), ("eyeamber", 3.6, None)],
        mat_comic_rules=[
            (["water", "eye"], {"ink": 0.24, "hatch": 0.04, "sss": 0.94}),
            (["carapace", "hex", "scale"], {"ink": 0.92, "hatch": 0.62, "sss": 0.20}),
            (["ofuda", "ward", "reed", "web"], {"ink": 0.78, "hatch": 0.44, "sss": 0.78}),
            (["gold", "rim"], {"ink": 0.88, "hatch": 0.36, "sss": 0.05}),
        ],
    )


# ===========================================================================
# PART 2: 5 FAUNA & SACRED WOLF (12k-30k tris LOD0, 2048x2048, all NLA)
# ===========================================================================

def remaster_animal_amaterasu_wolf() -> None:
    asset_name = "animal_amaterasu_wolf"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    body = _find_mesh(meshes, "Skeleton")
    reflector = _find_mesh(meshes, "Amaterasu_SolarReflector")
    flames = _find_mesh(meshes, "Amaterasu_SolarFlames")

    _make_procedural_material("Mat_AmaFurWhite", (0.95, 0.94, 0.90), (1.0, 0.99, 0.97), roughness=0.58, noise_scale=10.0)
    _make_procedural_material("Mat_AmaCrimsonSwirl", (0.84, 0.08, 0.08), (1.0, 0.24, 0.12), roughness=0.42, noise_scale=12.0, emission=(0.85, 0.14, 0.06), emission_strength=0.65)
    _make_procedural_material("Mat_AmaSolarGold", (0.95, 0.74, 0.18), (1.0, 0.90, 0.38), roughness=0.16, metallic=0.92, emission=(1.0, 0.68, 0.14), emission_strength=2.2)
    _make_procedural_material("Mat_AmaSolarFlameCore", (1.0, 0.42, 0.06), (1.0, 0.88, 0.24), roughness=0.14, emission=(1.0, 0.56, 0.10), emission_strength=3.6)

    # 1. Radiant Golden Solar Reflector Disc (Amaterasu_SolarReflector) in armature local space!
    r_mn, r_mx = _mesh_local_bbox(reflector)
    r_center = (r_mn + r_mx) * 0.5
    r_rad = max(0.45, (r_mx.x - r_mn.x) * 0.48)
    r_weights = _dominant_vertex_group(reflector) or {"Bone_005": 1.0}

    scr = SculptAdder(reflector)
    # Concentric sculpted Shinto sacred bronze-gold mirror rings & embossed lotus bezel
    scr.add_torus_ring(r_center, Vector((0.0, 0.0, 1.0)), r_rad * 1.02, 0.062, "Mat_AmaSolarGold", r_weights, major_segs=36, minor_segs=10, wave_amp=0.025, wave_freq=12)
    scr.add_torus_ring(r_center + Vector((0.0, 0.0, 0.025)), Vector((0.0, 0.0, 1.0)), r_rad * 0.72, 0.036, "Mat_AmaSolarGold", r_weights, major_segs=28, minor_segs=8)
    scr.add_torus_ring(r_center + Vector((0.0, 0.0, 0.038)), Vector((0.0, 0.0, 1.0)), r_rad * 0.40, 0.028, "Mat_AmaSolarGold", r_weights, major_segs=24, minor_segs=8)
    # Central radiant solar jewel boss + 8 embossed radial spokes + 12 bezel studs
    scr.add_faceted_orb(r_center + Vector((0.0, 0.0, 0.04)), 0.13, "Mat_AmaSolarFlameCore", r_weights, segs=16, rings=10, fluting=0.12)
    for si in range(8):
        ang = math.tau * si / 8.0
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        scr.add_tube(
            [r_center + d * (r_rad * 0.25) + Vector((0.0, 0.0, 0.03)), r_center + d * (r_rad * 0.96) + Vector((0.0, 0.0, 0.02))],
            [0.032, 0.024],
            "Mat_AmaSolarGold",
            [r_weights] * 2,
            sides=6,
        )
        scr.add_faceted_orb(r_center + d * (r_rad * 1.02) + Vector((0.0, 0.0, 0.04)), 0.048, "Mat_AmaSolarFlameCore", r_weights, segs=10, rings=6)
    scr.commit()

    # 2. Swirling Okami-style Calligraphic Solar Flame Wreath on Amaterasu_SolarFlames!
    f_weights = _dominant_vertex_group(flames) or {"Bone_005": 1.0}
    scf = SculptAdder(flames)
    for fi in range(12):
        ang = math.tau * fi / 12.0
        rad_d = Vector((math.cos(ang), math.sin(ang), 0.0))
        tang_d = Vector((-math.sin(ang), math.cos(ang), 0.0))
        fl_len = r_rad * (0.68 if fi % 2 == 0 else 0.48)
        f_pts = [
            r_center + rad_d * (r_rad * 0.92),
            r_center + rad_d * (r_rad + fl_len * 0.42) + tang_d * (fl_len * 0.22) + Vector((0.0, 0.0, 0.08)),
            r_center + rad_d * (r_rad + fl_len * 0.78) + tang_d * (fl_len * 0.44) + Vector((0.0, 0.0, 0.16)),
            r_center + rad_d * (r_rad + fl_len * 1.05) + tang_d * (fl_len * 0.28) + Vector((0.0, 0.0, 0.22)),
        ]
        scf.add_ribbon(f_pts, [0.10, 0.14, 0.09, 0.018], 0.028, [Vector((0.0, 0.0, 1.0))] * 4, "Mat_AmaSolarFlameCore", [f_weights] * 4, width_segs=3, wave_amp=0.018)
    scf.commit()

    # 3. Sacred White Wolf sculpted celestial shoulder swirls, neck ruff & calligraphy-brush tail!
    scb = SculptAdder(body)
    h_n1, t_n1 = get_bone_head_tail(arm, "Neck1")
    h_n2, t_n2 = get_bone_head_tail(arm, "Neck2")
    # Divine crimson shoulder-scroll curls (Okami hallmark!)
    for side in (-1.0, 1.0):
        sh_b = f"FrontShoulder_{'L' if side > 0 else 'R'}"
        if sh_b not in arm.data.bones:
            sh_b = "Bone_001"
        s_base = h_n1 + Vector((side * 0.34, 0.02, -0.26))
        c_pts = [
            s_base,
            s_base + Vector((side * 0.08, 0.24, 0.06)),
            s_base + Vector((side * 0.12, 0.48, 0.24)),
            s_base + Vector((side * 0.08, 0.64, 0.14)),
        ]
        scb.add_ribbon(c_pts, [0.11, 0.14, 0.09, 0.02], 0.032, [Vector((0.0, 0.0, 1.0))] * 4, "Mat_AmaCrimsonSwirl", [{sh_b: 0.6, "Bone_001": 0.4}] * 4, width_segs=3, wave_amp=0.015)

    # Fluffy divine chest/neck ruff tufts
    for ri in range(8):
        ang = math.tau * ri / 8.0
        r_dir = Vector((math.cos(ang) * 0.32, 0.08, math.sin(ang) * 0.28))
        p0 = h_n2 + r_dir
        p1 = p0 + Vector((math.cos(ang) * 0.12, 0.28, math.sin(ang) * 0.08 - 0.10))
        p2 = p1 + Vector((math.cos(ang) * 0.06, 0.24, -0.12))
        scb.add_ribbon([p0, p1, p2], [0.13, 0.15, 0.025], 0.032, [Vector((-math.sin(ang), 0.0, math.cos(ang)))] * 3, "Mat_AmaFurWhite", [{"Neck2": 0.6, "Neck1": 0.4}] * 3, width_segs=2, wave_amp=0.012)

    # Celestial bushy calligraphy-brush tail along Tail1..Tail4 (driven by Spring_Tail_01..03!)
    t1h, _ = get_bone_head_tail(arm, "Tail1")
    t2h, _ = get_bone_head_tail(arm, "Tail2")
    t3h, _ = get_bone_head_tail(arm, "Tail3")
    t4h, t4t = get_bone_head_tail(arm, "Tail4")
    # Lush sweeping sculpted tail plume curving upward in an Okami ink-brush curl!
    tail_pts = [
        t1h,
        t2h + Vector((0.0, 0.18, 0.15)),
        t3h + Vector((0.0, 0.48, 0.48)),
        t4h + Vector((0.0, 0.82, 0.92)),
        t4h + Vector((0.0, 1.05, 1.38)),
    ]
    tail_ws = [{"Tail1": 1.0}, {"Tail2": 1.0}, {"Tail3": 1.0}, {"Tail4": 1.0}, {"Tail4": 1.0}]
    scb.add_tube(tail_pts, [0.16, 0.24, 0.28, 0.20, 0.035], "Mat_AmaFurWhite", tail_ws, sides=10, ridge_amp=0.16, ridge_freq=5.0, twist=1.6)
    # Swirling crimson tip-flames crowning the tail brush
    for ci in range(4):
        ang = math.tau * ci / 4.0
        off = Vector((math.cos(ang) * 0.14, 0.0, math.sin(ang) * 0.14))
        scb.add_ribbon(
            [tail_pts[2] + off, tail_pts[3] + off * 1.25, tail_pts[4] + off * 0.35],
            [0.10, 0.13, 0.02],
            0.028,
            [Vector((-math.sin(ang), 0.0, math.cos(ang)))] * 3,
            "Mat_AmaCrimsonSwirl",
            [{"Tail3": 0.5, "Tail4": 0.5}, {"Tail4": 1.0}, {"Tail4": 1.0}],
            width_segs=2,
            wave_amp=0.015,
        )
    scb.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tail",
            "parent": "Tail2",
            "points": [
                tail_pts[1],
                tail_pts[2],
                tail_pts[3],
                tail_pts[4],
            ],
            "radius": 0.72,
            "blend": 0.82,
            "target_meshes": ["Skeleton"],
        }
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=24000,
        target_max_tris=30000,
        disp_strength=0.0032,
        subsurf_overrides={"Skeleton": 2, "Amaterasu_SolarReflector": 1, "Amaterasu_SolarFlames": 1},
        spring_chains=spring_chains,
        emission_boosts=[("solarfire", 3.4, None), ("solarflame", 3.6, None), ("reflector", 2.0, None), ("solargold", 2.2, None)],
        mat_comic_rules=[
            (["solarfire", "solarflame"], {"ink": 0.25, "hatch": 0.05, "sss": 0.94}),
            (["reflector", "solargold"], {"ink": 0.84, "hatch": 0.32, "sss": 0.12}),
            (["fur", "crimson"], {"ink": 0.78, "hatch": 0.44, "sss": 0.55}),
        ],
        asset_scale=0.415,
    )


def remaster_animal_deer() -> None:
    asset_name = "animal_deer"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    antlers = _find_mesh(meshes, "Deer_Antlers")
    body = _find_mesh(meshes, "deerskin")

    _make_procedural_material("Mat_DeerAntlerIvory", (0.48, 0.38, 0.28), (0.86, 0.78, 0.64), roughness=0.44, noise_scale=12.0)

    # Read exact local bbox & vertex weights of Deer_Antlers so our sculpted branching Sika antlers align 100%!
    a_mn, a_mx = _mesh_local_bbox(antlers)
    a_weights = _dominant_vertex_group(antlers) or {"prop-antler-node": 1.0}
    base_y = a_mn.y * 0.62 + a_mx.y * 0.38
    base_z = a_mn.z + 0.04

    sca = SculptAdder(antlers)
    for side in (-1.0, 1.0):
        # Graceful sweeping main beam of Sika deer antler
        p0 = Vector((side * 0.11, base_y, base_z))
        p1 = p0 + Vector((side * 0.22, 0.14, 0.24))
        p2 = p1 + Vector((side * 0.24, 0.22, 0.34))
        p3 = p2 + Vector((side * 0.12, 0.12, 0.36))
        p4 = p3 + Vector((side * -0.04, -0.08, 0.26))
        sca.add_tube([p0, p1, p2, p3, p4], [0.052, 0.044, 0.036, 0.024, 0.008], "Mat_DeerAntlerIvory", [a_weights] * 5, sides=8, ridge_amp=0.14, ridge_freq=6.0)
        # Brow tine (sweeping forward & up)
        b1 = p1 + Vector((side * 0.06, -0.22, 0.18))
        b2 = b1 + Vector((side * 0.02, -0.14, 0.22))
        sca.add_tube([p1, b1, b2], [0.030, 0.020, 0.006], "Mat_DeerAntlerIvory", [a_weights] * 3, sides=6)
        # Bez / Trez tine (forking outward & upward)
        t1 = p2 + Vector((side * 0.16, -0.14, 0.24))
        t2 = t1 + Vector((side * 0.08, -0.06, 0.22))
        sca.add_tube([p2, t1, t2], [0.028, 0.018, 0.006], "Mat_DeerAntlerIvory", [a_weights] * 3, sides=6)
        # Royal crown fork tine
        c1 = p3 + Vector((side * 0.14, 0.14, 0.22))
        sca.add_tube([p3, c1], [0.022, 0.006], "Mat_DeerAntlerIvory", [a_weights] * 2, sides=6)
    sca.commit()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=15000,
        target_max_tris=20000,
        disp_strength=0.0028,
        subsurf_overrides={"deerskin": 3, "Deer_Antlers": 1},
        mat_comic_rules=[
            (["antler", "prop"], {"ink": 0.88, "hatch": 0.45, "sss": 0.22}),
            (["deer", "mat"], {"ink": 0.80, "hatch": 0.48, "sss": 0.46}),
        ],
        asset_scale=0.38,
    )


def remaster_animal_fox() -> None:
    asset_name = "animal_fox"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    body = meshes[0]

    _make_procedural_material("Mat_FoxFurRed", (0.76, 0.24, 0.06), (0.94, 0.42, 0.12), roughness=0.64, noise_scale=12.0)
    _make_procedural_material("Mat_FoxTailWhite", (0.92, 0.88, 0.80), (1.0, 0.98, 0.94), roughness=0.62, noise_scale=14.0)

    sc = SculptAdder(body)
    t1h, _ = get_bone_head_tail(arm, "Tail1")
    t2h, _ = get_bone_head_tail(arm, "Tail2")
    t3h, _ = get_bone_head_tail(arm, "Tail3")
    t4h, t4t = get_bone_head_tail(arm, "Tail4")
    h_head, _ = get_bone_head_tail(arm, "Head")

    # Lush sculpted fluffy woodland red fox tail with crisp white brush tip!
    tail_pts = [
        t1h,
        t2h + Vector((0.0, 0.16, 0.06)),
        t3h + Vector((0.0, 0.42, 0.08)),
        t4h + Vector((0.0, 0.72, 0.02)),
        t4h + Vector((0.0, 1.02, -0.08)),
    ]
    tail_ws = [{"Tail1": 1.0}, {"Tail2": 1.0}, {"Tail3": 1.0}, {"Tail4": 1.0}, {"Tail4": 1.0}]
    sc.add_tube(tail_pts[:4], [0.14, 0.23, 0.26, 0.20], "Mat_FoxFurRed", tail_ws[:4], sides=10, ridge_amp=0.14, ridge_freq=5.0)
    sc.add_tube(tail_pts[3:], [0.19, 0.03], "Mat_FoxTailWhite", tail_ws[3:], sides=10, ridge_amp=0.12, ridge_freq=4.0)

    # Fluffy fox cheek tufts
    for side in (-1.0, 1.0):
        c0 = h_head + Vector((side * 0.18, -0.10, -0.12))
        c1 = c0 + Vector((side * 0.14, 0.14, -0.06))
        sc.add_ribbon([c0, c1], [0.12, 0.025], 0.032, [Vector((0.0, 0.0, 1.0))] * 2, "Mat_FoxTailWhite", [{"Head": 1.0}] * 2, width_segs=2)
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tail",
            "parent": "Tail3",
            "points": [tail_pts[2], tail_pts[3], tail_pts[4]],
            "radius": 0.65,
            "blend": 0.80,
        }
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=14000,
        target_max_tris=19000,
        disp_strength=0.0032,
        subsurf_overrides={body.name: 2},
        spring_chains=spring_chains,
        mat_comic_rules=[
            (["fur", "fox", "kitsune", "tail"], {"ink": 0.80, "hatch": 0.50, "sss": 0.48}),
        ],
        asset_scale=0.25,
    )


def remaster_animal_wolf() -> None:
    asset_name = "animal_wolf"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    body = meshes[0]

    _make_procedural_material("Mat_WolfManeFur", (0.24, 0.25, 0.28), (0.54, 0.53, 0.50), roughness=0.66, noise_scale=12.0)
    _make_procedural_material("Mat_WolfManeTip", (0.14, 0.14, 0.17), (0.36, 0.35, 0.34), roughness=0.64, noise_scale=14.0)

    sc = SculptAdder(body)
    h_n1, _ = get_bone_head_tail(arm, "Neck1")
    h_n2, _ = get_bone_head_tail(arm, "Neck2")
    t1h, _ = get_bone_head_tail(arm, "Tail1")
    t2h, _ = get_bone_head_tail(arm, "Tail2")
    t3h, _ = get_bone_head_tail(arm, "Tail3")
    t4h, _ = get_bone_head_tail(arm, "Tail4")

    # Wild mountain-wolf shaggy ruff mane wrapping Neck1/Neck2/shoulders
    for ri in range(12):
        ang = math.tau * ri / 12.0
        r0 = h_n2 + Vector((math.cos(ang) * 0.30, 0.08, math.sin(ang) * 0.26))
        r1 = r0 + Vector((math.cos(ang) * 0.14, 0.32, math.sin(ang) * 0.10 - 0.12))
        r2 = r1 + Vector((math.cos(ang) * 0.06, 0.28, -0.14))
        sc.add_ribbon([r0, r1, r2], [0.13, 0.15, 0.025], 0.036, [Vector((-math.sin(ang), 0.0, math.cos(ang)))] * 3, "Mat_WolfManeFur" if ri % 2 == 0 else "Mat_WolfManeTip", [{"Neck2": 0.5, "Neck1": 0.5}] * 3, width_segs=2, wave_amp=0.015)

    # Bushy sculpted mountain-wolf tail
    tail_pts = [
        t1h,
        t2h + Vector((0.0, 0.14, -0.06)),
        t3h + Vector((0.0, 0.36, -0.18)),
        t4h + Vector((0.0, 0.62, -0.34)),
    ]
    tail_ws = [{"Tail1": 1.0}, {"Tail2": 1.0}, {"Tail3": 1.0}, {"Tail4": 1.0}]
    sc.add_tube(tail_pts, [0.15, 0.22, 0.20, 0.035], "Mat_WolfManeTip", tail_ws, sides=10, ridge_amp=0.16, ridge_freq=5.0)
    sc.commit()

    spring_chains = [
        {
            "prefix": "Spring_Tail",
            "parent": "Tail3",
            "points": [tail_pts[1], tail_pts[2], tail_pts[3]],
            "radius": 0.62,
            "blend": 0.78,
        }
    ]

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=15000,
        target_max_tris=20000,
        disp_strength=0.0036,
        subsurf_overrides={body.name: 2},
        spring_chains=spring_chains,
        mat_comic_rules=[
            (["wolf", "mane", "fur"], {"ink": 0.84, "hatch": 0.56, "sss": 0.40}),
        ],
        asset_scale=0.38,
    )


def remaster_animal_sheep() -> None:
    asset_name = "animal_sheep"
    arm, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    body = meshes[0]

    _make_procedural_material("Mat_SheepFleeceSculpt", (0.86, 0.82, 0.72), (0.98, 0.96, 0.90), roughness=0.78, noise_scale=10.0)

    # Sculpted cloud-like woolly fleece tufts distributed over Body_Front / Body_Rear / Butt / Tail
    rng = random.Random(303)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    deform_layer = bm.verts.layers.deform.verify()

    fleece_mat = bpy.data.materials["Mat_SheepFleeceSculpt"]
    body.data.materials.append(fleece_mat)
    mat_idx = len(body.material_slots) - 1

    def _vg(bname: str) -> int:
        vg = body.vertex_groups.get(bname)
        if vg is None:
            vg = body.vertex_groups.new(name=bname)
        return vg.index

    # Compute fleece puff centers around torso & rump (matching sheep-Geometry-mesh LOCAL bb: X[-0.54..0.53], Y[-1.27..1.75], Z[0..2.02])
    fleece_zones = [
        ("Body_Front", Vector((0.0, 0.42, 1.32)), Vector((0.40, 0.42, 0.36)), 14),
        ("Body_Rear", Vector((0.0, -0.25, 1.34)), Vector((0.42, 0.46, 0.38)), 16),
        ("Butt", Vector((0.0, -0.82, 1.36)), Vector((0.36, 0.34, 0.34)), 10),
    ]
    for bname, center, ext, count in fleece_zones:
        b_idx = _vg(bname) if bname in arm.data.bones else _vg("ThreeBagsFull")
        for _ in range(count):
            th = rng.uniform(0.0, math.tau)
            el = rng.uniform(-0.35, 0.88)
            p = center + Vector((math.cos(th) * math.cos(el) * ext.x, math.sin(th) * math.cos(el) * ext.y, math.sin(el) * ext.z))
            r = rng.uniform(0.18, 0.27)
            before_v = len(bm.verts)
            _add_organic_puff(bm, p, Vector((r, r * 1.05, r * 0.92)), mat_idx, rng, subdiv=1, lobe_amp=0.16)
            bm.verts.ensure_lookup_table()
            for vi in range(before_v, len(bm.verts)):
                bm.verts[vi][deform_layer][b_idx] = 1.0

    # Fluffy cotton puff tail on Tail bone
    if "Tail" in arm.data.bones:
        th, tt = get_bone_head_tail(arm, "Tail")
        tb_idx = _vg("Tail")
        before_v = len(bm.verts)
        _add_organic_puff(bm, th.lerp(tt, 0.45), Vector((0.18, 0.22, 0.18)), mat_idx, rng, subdiv=1, lobe_amp=0.14)
        bm.verts.ensure_lookup_table()
        for vi in range(before_v, len(bm.verts)):
            bm.verts[vi][deform_layer][tb_idx] = 1.0

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="yokai_animals",
        arm=arm,
        meshes=meshes,
        target_min_tris=12000,
        target_max_tris=17000,
        disp_strength=0.0042,
        subsurf_overrides={body.name: 2},
        mat_comic_rules=[
            (["sheep", "fleece"], {"ink": 0.74, "hatch": 0.42, "sss": 0.52}),
        ],
        asset_scale=0.64,
    )


# ===========================================================================
# PART 3: 4 HERO TREES WITH SPHERICAL-NORMAL CLOUD CANOPIES
# (18k-32k tris LOD0, TWO mesh families <Tree>_Trunk + <Tree>_*Canopy, 2048x2048)
# ===========================================================================

def _sculpt_tree_roots_and_boughs(
    trunk: bpy.types.Object,
    canopy_clusters: list[tuple[Vector, Vector, int]],
    bark_mat_name: str,
    rng: random.Random,
    num_roots: int = 6,
    bough_reach: bool = True,
) -> None:
    """Add gnarled surface roots gripping Z=0 and reaching secondary twigs into crown clusters."""
    sc = SculptAdder(trunk)
    t_mn, t_mx = _mesh_local_bbox(trunk)
    base_c = Vector(((t_mn.x + t_mx.x) * 0.5 * 0.2, (t_mn.y + t_mx.y) * 0.5 * 0.2, 0.0))

    # Gnarled flared surface roots
    for ri in range(num_roots):
        ang = math.tau * ri / num_roots + rng.uniform(-0.22, 0.22)
        r_dir = Vector((math.cos(ang), math.sin(ang), 0.0))
        r_len = rng.uniform(0.75, 1.25)
        r_pts = [
            base_c + r_dir * 0.12 + Vector((0.0, 0.0, 0.58)),
            base_c + r_dir * (r_len * 0.40) + Vector((0.0, 0.0, 0.24)),
            base_c + r_dir * (r_len * 0.78) + Vector((0.0, 0.0, 0.08)),
            base_c + r_dir * r_len + Vector((0.0, 0.0, -0.04)),
        ]
        sc.add_tube(r_pts, [0.16, 0.11, 0.065, 0.022], bark_mat_name, [{}] * 4, sides=8, ridge_amp=0.18, ridge_freq=4.0, twist=0.8)

    if bough_reach and canopy_clusters:
        # Secondary twisting twigs bridging upper trunk core into crown cloud clusters
        fork_z = t_mx.z * 0.55
        for c, rad, _ in canopy_clusters[:8]:
            start = Vector((c.x * 0.22, c.y * 0.22, min(fork_z, c.z - 0.85)))
            mid = start.lerp(c, 0.55) + Vector((rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18), 0.18))
            end = c - Vector((0.0, 0.0, rad.z * 0.35))
            sc.add_tube([start, mid, end], [0.095, 0.062, 0.028], bark_mat_name, [{}] * 3, sides=7, ridge_amp=0.14, ridge_freq=4.0)
    sc.commit()


def remaster_tree_sakura() -> None:
    asset_name = "tree_sakura"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    trunk = _find_mesh(meshes, "Sakura_Trunk")
    ref_canopy = _find_mesh(meshes, "Sakura_Blossom_Canopy")
    clusters = _extract_mesh_islands(ref_canopy)

    # Remove old low-poly alpha-card sprig/weeping/ground planes + old canopy
    to_del = [m for m in meshes if m != trunk]
    _delete_objects(to_del)

    trunk.name = "Sakura_Trunk"
    trunk.data.name = "Sakura_Trunk"

    rng = random.Random(101)
    _make_procedural_material("Mat_SakuraBarkAAA", (0.14, 0.09, 0.08), (0.28, 0.20, 0.17), roughness=0.82, noise_scale=8.0)
    _make_procedural_material("Mat_SakuraBlossomInner", (0.86, 0.38, 0.54), (0.98, 0.62, 0.74), roughness=0.62, noise_scale=7.5, z_grad=(2.6, 5.9))
    _make_procedural_material("Mat_SakuraBlossomOuter", (0.98, 0.68, 0.78), (1.0, 0.90, 0.94), roughness=0.58, noise_scale=9.5, z_grad=(2.8, 6.1))
    _make_procedural_material("Mat_SakuraBlossomAccent", (1.0, 0.80, 0.88), (1.0, 0.96, 0.98), roughness=0.55, noise_scale=12.0)

    _sculpt_tree_roots_and_boughs(trunk, clusters, "Mat_SakuraBarkAAA", rng, num_roots=7, bough_reach=True)

    # Build brand-new SOLID volumetric Sakura_Blossom_Canopy cloud clusters (ZERO alpha cards!)
    canopy = _create_empty_mesh_obj("Sakura_Blossom_Canopy")
    canopy.data.materials.append(bpy.data.materials["Mat_SakuraBlossomInner"])
    canopy.data.materials.append(bpy.data.materials["Mat_SakuraBlossomOuter"])
    canopy.data.materials.append(bpy.data.materials["Mat_SakuraBlossomAccent"])

    bm = bmesh.new()
    cluster_centers: list[Vector] = []
    for ci, (c, rad, _) in enumerate(clusters):
        cluster_centers.append(c.copy())
        # Dense inner core cloud pillow
        _add_organic_puff(bm, c, Vector((rad.x * 0.96, rad.y * 0.96, max(0.42, rad.z * 1.45))), 0, rng, subdiv=2, lobe_amp=0.22, flatten_bottom=0.25)
        # 12-16 overlapping sculpted outer blossom rosette puffs per macro cluster!
        n_puffs = 14 if ci < 8 else 11
        for pi in range(n_puffs):
            ang = math.tau * pi / n_puffs + rng.uniform(-0.22, 0.22)
            el = rng.uniform(-0.25, 0.78)
            dist_f = rng.uniform(0.55, 1.08)
            pc = c + Vector((
                math.cos(ang) * math.cos(el) * rad.x * dist_f,
                math.sin(ang) * math.cos(el) * rad.y * dist_f,
                math.sin(el) * max(0.36, rad.z * 1.45) * dist_f,
            ))
            pr = rng.uniform(0.28, 0.48)
            mat_i = 2 if el > 0.42 else 1
            _add_organic_puff(bm, pc, Vector((pr, pr * rng.uniform(0.88, 1.15), pr * rng.uniform(0.68, 0.95))), mat_i, rng, subdiv=1, lobe_amp=0.26, flatten_bottom=0.18)
        # Sculpted weeping blossom garlands hanging gracefully below outer sakura clusters
        if c.z < 4.5 and (c.x * c.x + c.y * c.y) > 1.4:
            for wi in range(2):
                w_base = c + Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), -rad.z * 0.7))
                for step in range(3):
                    wc = w_base + Vector((rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), -0.22 * (step + 1)))
                    wr = 0.20 - step * 0.04
                    _add_organic_puff(bm, wc, Vector((wr, wr, wr * 1.25)), 1, rng, subdiv=1, lobe_amp=0.22)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(canopy.data)
    bm.free()
    canopy.data.update()

    # Subdivide & bark-sculpt trunk cleanly while preserving exact canopy cloud tris
    apply_subsurf_and_sculpt([trunk], target_min_tris=7500, target_max_tris=9500, disp_strength=0.0055, subsurf_levels_override={"Sakura_Trunk": 1})

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[trunk, canopy],
        target_min_tris=18000,
        target_max_tris=32000,
        disp_strength=0.0030,
        subsurf_overrides={"Sakura_Trunk": 0, "Sakura_Blossom_Canopy": 1},
        skip_subsurf_disp=True,
        mat_comic_rules=[
            (["blossom", "sakura_canopy"], {"ink": 0.48, "hatch": 0.22, "sss": 0.96}),
            (["bark"], {"ink": 0.92, "hatch": 0.68, "sss": 0.08}),
        ],
        spherical_canopy_map={"Sakura_Blossom_Canopy": cluster_centers},
        asset_scale=2.2,
    )


def remaster_tree_maple() -> None:
    asset_name = "tree_maple"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    trunk = _find_mesh(meshes, "Maple_Trunk")
    ref_canopy = _find_mesh(meshes, "Maple_Foliage_Canopy")
    clusters = _extract_mesh_islands(ref_canopy)

    _delete_objects([m for m in meshes if m != trunk])
    trunk.name = "Maple_Trunk"
    trunk.data.name = "Maple_Trunk"

    rng = random.Random(202)
    _make_procedural_material("Mat_MapleBarkAAA", (0.16, 0.12, 0.10), (0.32, 0.26, 0.20), roughness=0.84, noise_scale=8.5)
    _make_procedural_material("Mat_MapleDeepCrimson", (0.48, 0.05, 0.04), (0.82, 0.12, 0.06), roughness=0.62, noise_scale=7.5, z_grad=(2.2, 5.6))
    _make_procedural_material("Mat_MapleVermilion", (0.88, 0.16, 0.05), (0.98, 0.36, 0.08), roughness=0.58, noise_scale=9.0, z_grad=(2.5, 5.7))
    _make_procedural_material("Mat_MapleSunGold", (0.96, 0.46, 0.08), (1.0, 0.72, 0.18), roughness=0.56, noise_scale=11.0)

    _sculpt_tree_roots_and_boughs(trunk, clusters, "Mat_MapleBarkAAA", rng, num_roots=6, bough_reach=True)

    # Solid volumetric Momiji pagoda-tier cloud canopy: Maple_Leaves_Canopy!
    canopy = _create_empty_mesh_obj("Maple_Leaves_Canopy")
    canopy.data.materials.append(bpy.data.materials["Mat_MapleDeepCrimson"])
    canopy.data.materials.append(bpy.data.materials["Mat_MapleVermilion"])
    canopy.data.materials.append(bpy.data.materials["Mat_MapleSunGold"])

    bm = bmesh.new()
    cluster_centers: list[Vector] = []
    for ci, (c, rad, _) in enumerate(clusters):
        cluster_centers.append(c.copy())
        # Horizontal flattened Japanese maple shelf pillow
        _add_organic_puff(bm, c, Vector((rad.x * 0.92, rad.y * 0.92, max(0.32, rad.z * 1.15))), 0, rng, subdiv=2, lobe_amp=0.24, flatten_bottom=0.42)
        n_puffs = 16
        for pi in range(n_puffs):
            ang = math.tau * pi / n_puffs + rng.uniform(-0.18, 0.18)
            el = rng.uniform(-0.15, 0.65)
            df = rng.uniform(0.55, 1.04)
            pc = c + Vector((
                math.cos(ang) * math.cos(el) * rad.x * df,
                math.sin(ang) * math.cos(el) * rad.y * df,
                math.sin(el) * max(0.30, rad.z * 1.25) * df,
            ))
            pr = rng.uniform(0.30, 0.50)
            mat_i = 2 if (c.z > 4.2 and el > 0.25) else (1 if pi % 3 != 0 else 0)
            _add_organic_puff(bm, pc, Vector((pr * 1.15, pr * 1.15, pr * 0.58)), mat_i, rng, subdiv=1, lobe_amp=0.28, flatten_bottom=0.38)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(canopy.data)
    bm.free()
    canopy.data.update()

    apply_subsurf_and_sculpt([trunk], target_min_tris=6500, target_max_tris=9000, disp_strength=0.0055, subsurf_levels_override={"Maple_Trunk": 2})

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[trunk, canopy],
        target_min_tris=18000,
        target_max_tris=32000,
        disp_strength=0.0030,
        subsurf_overrides={"Sakura_Trunk": 0, "Sakura_Blossom_Canopy": 1},
        skip_subsurf_disp=True,
        mat_comic_rules=[
            (["crimson", "vermilion", "sungold", "maple_canopy"], {"ink": 0.52, "hatch": 0.25, "sss": 0.94}),
            (["bark"], {"ink": 0.92, "hatch": 0.68, "sss": 0.08}),
        ],
        spherical_canopy_map={"Maple_Leaves_Canopy": cluster_centers},
        asset_scale=2.0,
    )


def remaster_tree_bamboo() -> None:
    asset_name = "tree_bamboo"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    trunk = _find_mesh(meshes, "Bamboo_Culms")
    ref_canopy = _find_mesh(meshes, "Bamboo_Leaves_Canopy")
    culm_islands = _extract_mesh_islands(trunk)
    c_mn, c_mx = _mesh_local_bbox(ref_canopy)
    _delete_objects([m for m in meshes if m != trunk])

    trunk.name = "Bamboo_Trunk"
    trunk.data.name = "Bamboo_Trunk"

    rng = random.Random(303)
    _make_procedural_material("Mat_BambooCulmAAA", (0.20, 0.46, 0.16), (0.44, 0.68, 0.24), roughness=0.42, noise_scale=9.0, z_grad=(0.0, 7.2))
    _make_procedural_material("Mat_BambooNodeRing", (0.36, 0.42, 0.18), (0.56, 0.58, 0.28), roughness=0.58, noise_scale=16.0)
    _make_procedural_material("Mat_BambooLeafDeep", (0.12, 0.44, 0.16), (0.24, 0.64, 0.22), roughness=0.52, noise_scale=10.0, z_grad=(2.6, 7.6))
    _make_procedural_material("Mat_BambooLeafSun", (0.28, 0.72, 0.26), (0.54, 0.88, 0.36), roughness=0.48, noise_scale=12.0, z_grad=(3.2, 7.8))

    # Add sculpted bamboo node joint rings & delicate arching side twigs onto Bamboo_Trunk!
    sc = SculptAdder(trunk)
    stalk_anchors: list[tuple[Vector, float]] = []
    for c, rad, _ in culm_islands[:10]:
        if rad.z < 1.2:
            continue
        top_z = c.z + rad.z
        stalk_anchors.append((Vector((c.x, c.y, 0.0)), top_z))
        # Raised bamboo nodal rings every ~0.68m along each stalk
        z = 0.45
        while z < top_z - 0.35:
            r_stalk = max(0.032, min(0.075, (rad.x + rad.y) * 0.35 * (1.0 - 0.35 * (z / top_z))))
            sc.add_torus_ring(Vector((c.x, c.y, z)), Vector((0.0, 0.0, 1.0)), r_stalk, 0.014, "Mat_BambooNodeRing", [{}][0], major_segs=12, minor_segs=5)
            z += 0.68
        # Slender side shoots in upper canopy zone
        for si in range(4):
            sz = top_z * (0.46 + si * 0.15)
            ang = rng.uniform(0.0, math.tau)
            sd = Vector((math.cos(ang), math.sin(ang), 0.35)).normalized()
            p0 = Vector((c.x, c.y, sz))
            p1 = p0 + sd * 0.42
            p2 = p1 + sd * 0.34 - Vector((0.0, 0.0, 0.10))
            sc.add_tube([p0, p1, p2], [0.018, 0.011, 0.004], "Mat_BambooCulmAAA", [{}] * 3, sides=5)
    sc.commit()

    # Build SOLID volumetric cascading Bamboo_Leaf_Canopy (feathery 3D sculpted leaf fans + airy foliage puffs!)
    canopy = _create_empty_mesh_obj("Bamboo_Leaf_Canopy")
    canopy.data.materials.append(bpy.data.materials["Mat_BambooLeafDeep"])
    canopy.data.materials.append(bpy.data.materials["Mat_BambooLeafSun"])

    bm = bmesh.new()
    cluster_centers: list[Vector] = []
    if not stalk_anchors:
        stalk_anchors = [(Vector((0.0, 0.0, 0.0)), 7.2)]

    for ci, (base_xy, top_z) in enumerate(stalk_anchors):
        # 3 cascading foliage cluster tiers per bamboo culm
        for tier in range(3):
            tz = top_z * (0.50 + tier * 0.22)
            rad_spread = 0.52 + (2 - tier) * 0.16
            ang_off = ci * 1.15 + tier * 2.1
            cc = Vector((base_xy.x + math.cos(ang_off) * 0.28, base_xy.y + math.sin(ang_off) * 0.28, tz))
            cluster_centers.append(cc)

            # Soft volumetric inner foliage cushion + 6 radiating 3D multi-blade sculpted bamboo leaf fans!
            _add_organic_puff(bm, cc, Vector((0.36, 0.36, 0.22)), 0, rng, subdiv=1, lobe_amp=0.28, flatten_bottom=0.30)
            for fi in range(6):
                fang = ang_off + math.tau * fi / 6.0 + rng.uniform(-0.2, 0.2)
                fdir = Vector((math.cos(fang), math.sin(fang), rng.uniform(-0.12, 0.36))).normalized()
                forig = cc + Vector((math.cos(fang) * rad_spread * 0.35, math.sin(fang) * rad_spread * 0.35, rng.uniform(-0.18, 0.18)))
                _add_leaf_blade_fan(
                    bm,
                    forig,
                    fdir,
                    Vector((0.0, 0.0, 1.0)),
                    mat_idx=1 if (tier == 2 or fi % 2 == 0) else 0,
                    num_blades=5,
                    blade_len=rng.uniform(0.55, 0.82),
                    blade_w=rng.uniform(0.068, 0.095),
                    spread_deg=76.0,
                    droop=rng.uniform(0.20, 0.34),
                )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(canopy.data)
    bm.free()
    canopy.data.update()

    apply_subsurf_and_sculpt([trunk], target_min_tris=6500, target_max_tris=9000, disp_strength=0.0020, subsurf_levels_override={"Bamboo_Trunk": 1})

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[trunk, canopy],
        target_min_tris=18000,
        target_max_tris=32000,
        disp_strength=0.0022,
        skip_subsurf_disp=True,
        mat_comic_rules=[
            (["bambooleaf"], {"ink": 0.54, "hatch": 0.26, "sss": 0.92}),
            (["culm", "node"], {"ink": 0.84, "hatch": 0.48, "sss": 0.18}),
        ],
        spherical_canopy_map={"Bamboo_Leaf_Canopy": cluster_centers},
        asset_scale=2.2,
    )


def remaster_tree_pine() -> None:
    asset_name = "tree_pine"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    trunk = _find_mesh(meshes, "Pine_Trunk")
    ref_canopy = _find_mesh(meshes, "Pine_Needle_Canopy")
    clusters = _extract_mesh_islands(ref_canopy)

    _delete_objects([m for m in meshes if m != trunk])
    trunk.name = "Pine_Trunk"
    trunk.data.name = "Pine_Trunk"

    rng = random.Random(404)
    _make_procedural_material("Mat_PineBarkAAA", (0.14, 0.09, 0.06), (0.30, 0.20, 0.13), roughness=0.88, noise_scale=7.5, voronoi=True)
    _make_procedural_material("Mat_PineNeedleDeep", (0.06, 0.22, 0.12), (0.14, 0.36, 0.18), roughness=0.68, noise_scale=11.0, z_grad=(2.6, 6.8))
    _make_procedural_material("Mat_PineNeedleSun", (0.16, 0.44, 0.22), (0.32, 0.62, 0.28), roughness=0.62, noise_scale=13.0, z_grad=(3.0, 7.0))

    _sculpt_tree_roots_and_boughs(trunk, clusters, "Mat_PineBarkAAA", rng, num_roots=7, bough_reach=True)

    # Solid volumetric Niwaki / Kuromatsu sculpted cloud pads: Pine_Needle_Canopy!
    canopy = _create_empty_mesh_obj("Pine_Needle_Canopy")
    canopy.data.materials.append(bpy.data.materials["Mat_PineNeedleDeep"])
    canopy.data.materials.append(bpy.data.materials["Mat_PineNeedleSun"])

    bm = bmesh.new()
    cluster_centers: list[Vector] = []
    for ci, (c, rad, _) in enumerate(clusters):
        cluster_centers.append(c.copy())
        # Iconic flat-bottomed Japanese pine cloud pad cushion
        _add_organic_puff(bm, c, Vector((rad.x * 0.96, rad.y * 0.96, max(0.36, rad.z * 1.15))), 0, rng, subdiv=2, lobe_amp=0.20, flatten_bottom=0.58)
        # 14 overlapping sculpted cushion puffs & spiky pine-needle rosette tufts along rim
        n_puffs = 14
        for pi in range(n_puffs):
            ang = math.tau * pi / n_puffs + rng.uniform(-0.16, 0.16)
            el = rng.uniform(-0.08, 0.65)
            df = rng.uniform(0.55, 1.04)
            pc = c + Vector((
                math.cos(ang) * math.cos(el) * rad.x * df,
                math.sin(ang) * math.cos(el) * rad.y * df,
                math.sin(el) * max(0.32, rad.z * 1.15) * df,
            ))
            pr = rng.uniform(0.28, 0.46)
            _add_organic_puff(bm, pc, Vector((pr * 1.18, pr * 1.18, pr * 0.56)), 1 if el > 0.22 else 0, rng, subdiv=1, lobe_amp=0.26, flatten_bottom=0.52)
        # Radiating sculpted pine-needle tuft fans fringing the pad silhouette
        for ti in range(6):
            tang = math.tau * ti / 6.0 + ci * 0.6
            tdir = Vector((math.cos(tang), math.sin(tang), 0.26)).normalized()
            torig = c + Vector((math.cos(tang) * rad.x * 0.72, math.sin(tang) * rad.y * 0.72, 0.06))
            _add_leaf_blade_fan(bm, torig, tdir, Vector((0.0, 0.0, 1.0)), mat_idx=1, num_blades=4, blade_len=0.42, blade_w=0.065, spread_deg=65.0, droop=0.05)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(canopy.data)
    bm.free()
    canopy.data.update()

    apply_subsurf_and_sculpt([trunk], target_min_tris=6500, target_max_tris=9000, disp_strength=0.0062, subsurf_levels_override={"Pine_Trunk": 2})

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[trunk, canopy],
        target_min_tris=18000,
        target_max_tris=32000,
        disp_strength=0.0032,
        skip_subsurf_disp=True,
        mat_comic_rules=[
            (["needle", "pine_canopy"], {"ink": 0.58, "hatch": 0.30, "sss": 0.88}),
            (["bark"], {"ink": 0.94, "hatch": 0.72, "sss": 0.08}),
        ],
        spherical_canopy_map={"Pine_Needle_Canopy": cluster_centers},
        asset_scale=2.2,
    )


# ===========================================================================
# PART 4: 3 RESOURCE NODES & 5 VALLEY PROPS (14k-38k tris LOD0, 2048x2048)
# ===========================================================================

def remaster_res_gold_mine() -> None:
    asset_name = "res_gold_mine"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    boulder = _find_mesh(meshes, "Untitled")
    amber = _find_mesh(meshes, "SpiritCrystal_AmberSpires")
    sakura = _find_mesh(meshes, "SpiritCrystal_SakuraSpires")

    boulder.name = "GoldMine_GraniteOutcrop"
    boulder.data.name = "GoldMine_GraniteOutcrop"

    _make_procedural_material("Mat_GoldOreSeamAAA", (0.94, 0.72, 0.14), (1.0, 0.88, 0.32), roughness=0.16, metallic=0.95, noise_scale=12.0, emission=(1.0, 0.68, 0.12), emission_strength=1.5)
    _make_procedural_material("Mat_GraniteStrataAAA", (0.12, 0.12, 0.14), (0.28, 0.27, 0.29), roughness=0.82, metallic=0.08, noise_scale=6.5, voronoi=True)
    _make_procedural_material("Mat_AmberCrystalAAA", (1.0, 0.66, 0.10), (1.0, 0.90, 0.34), roughness=0.12, metallic=0.72, noise_scale=8.0, emission=(1.0, 0.68, 0.10), emission_strength=3.2)
    _make_procedural_material("Mat_SakuraCrystalAAA", (0.96, 0.42, 0.56), (1.0, 0.78, 0.84), roughness=0.14, metallic=0.58, noise_scale=8.0, emission=(1.0, 0.48, 0.62), emission_strength=2.6)

    rng = random.Random(501)

    # 1. Add sculpted gleaming gold ore veins & fractured granite strata ledges onto GoldMine_GraniteOutcrop
    bm_b = bmesh.new()
    bm_b.from_mesh(boulder.data)
    boulder.data.materials.append(bpy.data.materials["Mat_GoldOreSeamAAA"])
    gold_mi = len(boulder.material_slots) - 1
    boulder.data.materials.append(bpy.data.materials["Mat_GraniteStrataAAA"])
    gran_mi = len(boulder.material_slots) - 1

    # Sparkling faceted gold nuggets & protruding ore veins gripping the granite outcrop
    for vi in range(28):
        ang = math.tau * vi / 28.0 + rng.uniform(-0.15, 0.15)
        dist = rng.uniform(0.75, 2.05)
        z = rng.uniform(0.18, 1.45) * (1.0 - 0.32 * (dist / 2.2))
        pos = Vector((math.cos(ang) * dist, math.sin(ang) * dist, z))
        r = rng.uniform(0.14, 0.30)
        _add_hex_crystal(bm_b, pos - Vector((0.0, 0.0, 0.1)), Vector((math.cos(ang) * 0.45, math.sin(ang) * 0.45, 0.85)), r * 1.4, r * 0.65, gold_mi, sides=6)
    # Stratified rock shelf buttresses around perimeter
    for ri in range(10):
        ang = math.tau * ri / 10.0 + 0.25
        dist = rng.uniform(1.35, 2.05)
        pos = Vector((math.cos(ang) * dist, math.sin(ang) * dist, 0.28))
        _add_organic_puff(bm_b, pos, Vector((0.55, 0.42, 0.34)), gran_mi, rng, subdiv=2, lobe_amp=0.22, flatten_bottom=0.5)
    bmesh.ops.recalc_face_normals(bm_b, faces=bm_b.faces)
    bm_b.to_mesh(boulder.data)
    bm_b.free()
    boulder.data.update()

    # 2. Bursting faceted hexagonal golden spirit crystal cluster on SpiritCrystal_AmberSpires!
    bm_a = bmesh.new()
    bm_a.from_mesh(amber.data)
    amber.data.materials.append(bpy.data.materials["Mat_AmberCrystalAAA"])
    amb_mi = len(amber.material_slots) - 1
    # Central towering cathedral crystal + 18 radiating faceted prisms
    _add_hex_crystal(bm_a, Vector((0.0, 0.0, 0.35)), Vector((0.08, -0.06, 1.0)), 3.25, 0.42, amb_mi, sides=6)
    for ci in range(18):
        ang = math.tau * ci / 18.0 + rng.uniform(-0.14, 0.14)
        rad_d = rng.uniform(0.32, 1.65)
        tilt = rng.uniform(0.20, 0.65)
        cdir = Vector((math.cos(ang) * tilt, math.sin(ang) * tilt, 1.0)).normalized()
        cbase = Vector((math.cos(ang) * rad_d, math.sin(ang) * rad_d, rng.uniform(0.15, 0.68)))
        clen = rng.uniform(0.95, 2.55) * (1.15 - 0.35 * (rad_d / 1.7))
        crad = clen * rng.uniform(0.12, 0.19)
        _add_hex_crystal(bm_a, cbase, cdir, clen, crad, amb_mi, sides=6)
    bmesh.ops.recalc_face_normals(bm_a, faces=bm_a.faces)
    bm_a.to_mesh(amber.data)
    bm_a.free()
    amber.data.update()

    # 3. Accent faceted rose-gold quartz spires on SpiritCrystal_SakuraSpires!
    bm_s = bmesh.new()
    bm_s.from_mesh(sakura.data)
    sakura.data.materials.append(bpy.data.materials["Mat_SakuraCrystalAAA"])
    sak_mi = len(sakura.material_slots) - 1
    for ci in range(12):
        ang = math.tau * ci / 12.0 + 0.35 + rng.uniform(-0.14, 0.14)
        rad_d = rng.uniform(0.45, 1.45)
        cdir = Vector((math.cos(ang) * 0.42, math.sin(ang) * 0.42, 0.92)).normalized()
        cbase = Vector((math.cos(ang) * rad_d, math.sin(ang) * rad_d, rng.uniform(0.12, 0.58)))
        clen = rng.uniform(0.75, 1.85)
        _add_hex_crystal(bm_s, cbase, cdir, clen, clen * 0.15, sak_mi, sides=6)
    bmesh.ops.recalc_face_normals(bm_s, faces=bm_s.faces)
    bm_s.to_mesh(sakura.data)
    bm_s.free()
    sakura.data.update()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[boulder, amber, sakura],
        target_min_tris=22000,
        target_max_tris=30000,
        disp_strength=0.0055,
        subsurf_overrides={"GoldMine_GraniteOutcrop": 1, "SpiritCrystal_AmberSpires": 1, "SpiritCrystal_SakuraSpires": 1},
        emission_boosts=[("amber", 3.2, None), ("sakura", 2.6, None), ("goldore", 1.6, None)],
        mat_comic_rules=[
            (["crystal", "amber", "sakura"], {"ink": 0.46, "hatch": 0.16, "sss": 0.85}),
            (["goldore"], {"ink": 0.84, "hatch": 0.30, "sss": 0.04}),
            (["boulder", "granite"], {"ink": 0.94, "hatch": 0.72, "sss": 0.06}),
        ],
        asset_scale=2.0,
    )


def remaster_res_stone_mine() -> None:
    asset_name = "res_stone_mine"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    rock = meshes[0]
    rock.name = "StoneMine_QuarryRock"
    rock.data.name = "StoneMine_QuarryRock"

    _make_procedural_material("Mat_QuarryBasaltAAA", (0.20, 0.22, 0.25), (0.46, 0.48, 0.50), roughness=0.84, noise_scale=5.5, voronoi=True)
    _make_procedural_material("Mat_QuarryChiselFace", (0.38, 0.40, 0.42), (0.60, 0.62, 0.64), roughness=0.72, noise_scale=11.0)
    _make_procedural_material("Mat_QuarryMossAAA", (0.14, 0.30, 0.11), (0.28, 0.48, 0.16), roughness=0.90, noise_scale=12.0)

    rng = random.Random(502)
    bm = bmesh.new()
    bm.from_mesh(rock.data)
    rock.data.materials.append(bpy.data.materials["Mat_QuarryBasaltAAA"])
    bas_mi = len(rock.material_slots) - 1
    rock.data.materials.append(bpy.data.materials["Mat_QuarryChiselFace"])
    chs_mi = len(rock.material_slots) - 1
    rock.data.materials.append(bpy.data.materials["Mat_QuarryMossAAA"])
    mos_mi = len(rock.material_slots) - 1

    # Add stratified beveled quarried stone blocks, fractured facets & mossy crevice bolsters!
    def _add_beveled_block(center: Vector, dims: Vector, rot_e: Euler, mat_i: int, bevel_w: float = 0.08) -> None:
        m = Matrix.Translation(center) @ rot_e.to_matrix().to_4x4() @ Matrix.Diagonal((dims.x, dims.y, dims.z, 1.0))
        ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
        verts = ret["verts"]
        vset = set(verts)
        edges = [e for e in bm.edges if e.verts[0] in vset and e.verts[1] in vset]
        bev = bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=2, affect="EDGES", clamp_overlap=True)
        all_f = [f for f in bm.faces if all(v in vset for v in f.verts)] + bev.get("faces", [])
        for f in all_f:
            f.material_index = mat_i
            f.smooth = False

    # Stratified central quarried monoliths with clean chisel-cut ledges
    strata = [
        (Vector((0.0, 0.0, 0.85)), Vector((2.15, 1.95, 1.65)), Euler((0.06, -0.08, 0.35)), bas_mi),
        (Vector((0.45, -0.35, 1.75)), Vector((1.45, 1.35, 1.55)), Euler((-0.10, 0.12, 0.95)), chs_mi),
        (Vector((-0.95, 0.45, 0.72)), Vector((1.55, 1.35, 1.35)), Euler((0.14, 0.08, -0.55)), bas_mi),
        (Vector((1.15, 0.85, 0.55)), Vector((1.25, 1.15, 1.05)), Euler((-0.08, -0.15, 1.25)), chs_mi),
        (Vector((-0.55, -1.25, 0.48)), Vector((1.35, 1.10, 0.95)), Euler((0.12, -0.10, 0.15)), bas_mi),
    ]
    for c, d, r, mi in strata:
        _add_beveled_block(c, d, r, mi, bevel_w=0.10)

    # Cleaved ashlar blocks & scattered quarry rubble around perimeter
    for bi in range(14):
        ang = math.tau * bi / 14.0 + rng.uniform(-0.15, 0.15)
        rad = rng.uniform(1.55, 2.35)
        c = Vector((math.cos(ang) * rad, math.sin(ang) * rad, rng.uniform(0.10, 0.38)))
        d = Vector((rng.uniform(0.35, 0.78), rng.uniform(0.30, 0.65), rng.uniform(0.24, 0.55)))
        _add_beveled_block(c, d, Euler((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), ang)), chs_mi if bi % 2 == 0 else bas_mi, bevel_w=0.05)

    # Lush mossy pads nestled in rock ledges & crevices
    for mi_i in range(10):
        ang = math.tau * mi_i / 10.0
        rad = rng.uniform(0.65, 1.65)
        pos = Vector((math.cos(ang) * rad, math.sin(ang) * rad, rng.uniform(0.35, 1.45)))
        _add_organic_puff(bm, pos, Vector((0.36, 0.32, 0.14)), mos_mi, rng, subdiv=1, lobe_amp=0.22, flatten_bottom=0.5)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(rock.data)
    bm.free()
    rock.data.update()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[rock],
        target_min_tris=18000,
        target_max_tris=26000,
        disp_strength=0.0072,
        subsurf_overrides={"StoneMine_QuarryRock": 2},
        mat_comic_rules=[
            (["moss"], {"ink": 0.76, "hatch": 0.44, "sss": 0.52}),
            (["basalt", "chisel", "stone", "rock"], {"ink": 0.94, "hatch": 0.74, "sss": 0.06}),
        ],
        asset_scale=2.0,
    )


def remaster_res_berry_bush() -> None:
    asset_name = "res_berry_bush"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    # Read reference bush envelope then replace legacy alpha-card Plane.002 with true solid AAA shrub!
    ref = meshes[0]
    r_mn, r_mx = _mesh_local_bbox(ref)
    _delete_objects(meshes)

    rng = random.Random(503)
    _make_procedural_material("Mat_BerryWoodStem", (0.20, 0.12, 0.07), (0.34, 0.22, 0.14), roughness=0.84, noise_scale=14.0)
    _make_procedural_material("Mat_BerryLeafDeep", (0.08, 0.30, 0.10), (0.16, 0.46, 0.14), roughness=0.58, noise_scale=12.0, z_grad=(0.0, 1.25))
    _make_procedural_material("Mat_BerryLeafSun", (0.18, 0.54, 0.16), (0.34, 0.72, 0.22), roughness=0.52, noise_scale=14.0, z_grad=(0.2, 1.35))
    _make_procedural_material("Mat_RubyBerryGloss", (0.72, 0.02, 0.06), (0.98, 0.12, 0.16), roughness=0.14, metallic=0.05, noise_scale=24.0)

    # 1. Woody base stems & branches (Berry_Branches)
    branches = _create_empty_mesh_obj("Berry_Branches")
    scb = SculptAdder(branches)
    for si in range(9):
        ang = math.tau * si / 9.0 + rng.uniform(-0.2, 0.2)
        dist = rng.uniform(0.35, 0.78)
        h = rng.uniform(0.45, 0.85)
        p0 = Vector((math.cos(ang) * 0.08, math.sin(ang) * 0.08, -0.04))
        p1 = Vector((math.cos(ang) * dist * 0.5, math.sin(ang) * dist * 0.5, h * 0.52))
        p2 = Vector((math.cos(ang) * dist, math.sin(ang) * dist, h))
        scb.add_tube([p0, p1, p2], [0.055, 0.036, 0.014], "Mat_BerryWoodStem", [{}] * 3, sides=6)
    scb.commit()

    # 2. Lush Volumetric Spherical-Normal Shrub + Glossy Ruby Berries (Berry_Canopy!)
    canopy = _create_empty_mesh_obj("Berry_Canopy")
    canopy.data.materials.append(bpy.data.materials["Mat_BerryLeafDeep"])
    canopy.data.materials.append(bpy.data.materials["Mat_BerryLeafSun"])
    canopy.data.materials.append(bpy.data.materials["Mat_RubyBerryGloss"])

    bm = bmesh.new()
    # 7 lush overlapping shrub cloud lobes matching reference bush footprint (~[-1.0..1.1], Z[0..1.25])
    lobe_defs = [
        (Vector((0.0, 0.0, 0.62)), Vector((0.68, 0.66, 0.54))),
        (Vector((0.55, 0.25, 0.48)), Vector((0.56, 0.52, 0.44))),
        (Vector((-0.52, 0.28, 0.46)), Vector((0.54, 0.52, 0.42))),
        (Vector((0.32, -0.50, 0.44)), Vector((0.52, 0.48, 0.40))),
        (Vector((-0.44, -0.42, 0.42)), Vector((0.50, 0.50, 0.38))),
        (Vector((0.08, 0.56, 0.46)), Vector((0.48, 0.46, 0.40))),
        (Vector((-0.10, -0.06, 0.86)), Vector((0.50, 0.48, 0.36))),
    ]
    cluster_centers: list[Vector] = []
    for li, (lc, lrad) in enumerate(lobe_defs):
        cluster_centers.append(lc.copy())
        _add_organic_puff(bm, lc, lrad * 0.88, 0, rng, subdiv=2, lobe_amp=0.22, flatten_bottom=0.35)
        # 12 overlapping leaf puffs per lobe
        for pi in range(12):
            ang = math.tau * pi / 12.0 + rng.uniform(-0.2, 0.2)
            el = rng.uniform(-0.18, 0.78)
            pc = lc + Vector((
                math.cos(ang) * math.cos(el) * lrad.x * 0.82,
                math.sin(ang) * math.cos(el) * lrad.y * 0.82,
                math.sin(el) * lrad.z * 0.85,
            ))
            pr = rng.uniform(0.18, 0.29)
            _add_organic_puff(bm, pc, Vector((pr, pr * 1.05, pr * 0.86)), 1 if el > 0.15 else 0, rng, subdiv=1, lobe_amp=0.25)

        # Clusters of glossy sculpted ruby berries nestled across sunlit bush surface!
        for bi in range(6):
            ang = math.tau * bi / 6.0 + li * 0.75 + rng.uniform(-0.2, 0.2)
            el = rng.uniform(0.05, 0.72)
            b_anchor = lc + Vector((
                math.cos(ang) * math.cos(el) * lrad.x * 0.96,
                math.sin(ang) * math.cos(el) * lrad.y * 0.96,
                math.sin(el) * lrad.z * 0.94,
            ))
            # 3-berry tight ruby cluster
            for k in range(3):
                bpos = b_anchor + Vector((rng.uniform(-0.048, 0.048), rng.uniform(-0.048, 0.048), rng.uniform(-0.036, 0.036)))
                ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rng.uniform(0.042, 0.056), matrix=Matrix.Translation(bpos))
                vset = set(ret["verts"])
                for f in bm.faces:
                    if all(v in vset for v in f.verts):
                        f.material_index = 2
                        f.smooth = True

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(canopy.data)
    bm.free()
    canopy.data.update()

    apply_subsurf_and_sculpt([branches], target_min_tris=1800, target_max_tris=2600, disp_strength=0.004, subsurf_levels_override={"Berry_Branches": 1})

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[branches, canopy],
        target_min_tris=14000,
        target_max_tris=20000,
        disp_strength=0.0025,
        skip_subsurf_disp=True,
        mat_comic_rules=[
            (["berryleaf"], {"ink": 0.50, "hatch": 0.24, "sss": 0.90}),
            (["rubyberry"], {"ink": 0.62, "hatch": 0.14, "sss": 0.68}),
            (["wood", "stem"], {"ink": 0.90, "hatch": 0.65, "sss": 0.10}),
        ],
        spherical_canopy_map={"Berry_Canopy": cluster_centers},
        asset_scale=1.0,
    )


def remaster_prop_torii_gate() -> None:
    asset_name = "prop_torii_gate"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    # Separate glowing chochin lanterns from main monumental Torii structure (triggers Godot SSS!)
    lantern_objs = [m for m in meshes if "chochin" in m.name.lower()]
    main_objs = [m for m in meshes if m not in lantern_objs]

    main_obj = _join_mesh_objects(main_objs, "Torii_Gate_Main")
    lantern_obj = _join_mesh_objects(lantern_objs, "Torii_Chochin_Lanterns") if lantern_objs else _create_empty_mesh_obj("Torii_Chochin_Lanterns")

    _make_procedural_material("Mat_ToriiGoldAAA", (0.90, 0.68, 0.18), (1.0, 0.86, 0.34), roughness=0.18, metallic=0.94, noise_scale=18.0)
    _make_procedural_material("Mat_ToriiCedarAAA", (0.10, 0.08, 0.07), (0.20, 0.16, 0.13), roughness=0.72, noise_scale=10.0)
    _make_procedural_material("Mat_ToriiGraniteAAA", (0.30, 0.31, 0.30), (0.48, 0.49, 0.45), roughness=0.86, noise_scale=9.0, voronoi=True)
    _make_procedural_material("Mat_ToriiRopeAAA", (0.68, 0.56, 0.34), (0.86, 0.76, 0.52), roughness=0.90, noise_scale=22.0)

    # Monumental architectural sculpting details on Torii_Gate_Main:
    # 1) Carved granite Kamebara octagonal pedestal moldings at both pillars (X = +/- 1.56, Z = 0..0.64)
    sc = SculptAdder(main_obj)
    for sx in (-1.56, 1.56):
        sc.add_torus_ring(Vector((sx, 0.0, 0.08)), Vector((0.0, 0.0, 1.0)), 0.38, 0.068, "Mat_ToriiGraniteAAA", {}, major_segs=16, minor_segs=8)
        sc.add_torus_ring(Vector((sx, 0.0, 0.56)), Vector((0.0, 0.0, 1.0)), 0.32, 0.048, "Mat_ToriiGraniteAAA", {}, major_segs=16, minor_segs=8)
        # Beveled bronze-gold pillar collars (Nemaki/Daiwa) at Z=0.66 and Z=4.68
        sc.add_torus_ring(Vector((sx, 0.0, 0.66)), Vector((0.0, 0.0, 1.0)), 0.25, 0.028, "Mat_ToriiGoldAAA", {}, major_segs=20, minor_segs=6)
        sc.add_torus_ring(Vector((sx, 0.0, 4.65)), Vector((0.0, 0.0, 1.0)), 0.24, 0.032, "Mat_ToriiGoldAAA", {}, major_segs=20, minor_segs=6)
        # Timber joinery wedges (Kusabi) where Nuki beam pierces pillars (Z=3.85)
        for wz in (-0.16, 0.16):
            sc.add_armor_plate(Vector((sx, 0.0, 3.85 + wz)), Vector((0.0, -1.0, 0.0)), Vector((1.0, 0.0, 0.0)), 0.52, 0.09, 0.06, 0.01, "Mat_ToriiCedarAAA", {}, segs_u=3, segs_v=2)

    # 2) Gilded central Gakuzuka nameplate plaque frame + embossed calligraphic crest (X=0, Z=4.32)
    sc.add_armor_plate(Vector((0.0, -0.18, 4.32)), Vector((0.0, -1.0, 0.0)), Vector((1.0, 0.0, 0.0)), 0.56, 0.78, 0.055, 0.015, "Mat_ToriiCedarAAA", {}, segs_u=4, segs_v=4)
    sc.add_torus_ring(Vector((0.0, -0.22, 4.32)), Vector((0.0, -1.0, 0.0)), 0.34, 0.024, "Mat_ToriiGoldAAA", {}, major_segs=24, minor_segs=6)
    # 3) Sweeping upturned Kasagi ridge finial trim & corner gilded scrolls (X = +/- 2.78, Z = 5.26)
    for sx in (-1.0, 1.0):
        kpts = [Vector((sx * 2.1, 0.0, 5.14)), Vector((sx * 2.55, 0.0, 5.24)), Vector((sx * 2.92, 0.0, 5.42))]
        sc.add_tube(kpts, [0.055, 0.048, 0.028], "Mat_ToriiGoldAAA", [{}] * 3, sides=8)
    # 4) Extra twisted Shimenawa braided rope relief coils spanning central arch (X=-1.38..1.38, Z=3.45->3.12)
    rope_pts = []
    rope_rads = []
    for ri in range(15):
        t = ri / 14.0
        rx = -1.38 + t * 2.76
        sag = math.sin(t * math.pi)
        rz = 3.52 - sag * 0.42
        rope_pts.append(Vector((rx, -0.20, rz)))
        rope_rads.append(0.045 + sag * 0.068)
    sc.add_tube(rope_pts, rope_rads, "Mat_ToriiRopeAAA", [{}] * 15, sides=10, ridge_amp=0.18, ridge_freq=3.0, twist=14.0)
    sc.commit()

    # Add sculpted bamboo hoop ribs & gilded hanging caps onto Torii_Chochin_Lanterns!
    scl = SculptAdder(lantern_obj)
    for sx in (-1.92, 1.92):
        for rz in (2.82, 2.94, 3.06, 3.18):
            scl.add_torus_ring(Vector((sx, -0.16, rz)), Vector((0.0, 0.0, 1.0)), 0.17, 0.012, "Mat_ToriiCedarAAA", {}, major_segs=18, minor_segs=5)
        scl.add_torus_ring(Vector((sx, -0.16, 3.28)), Vector((0.0, 0.0, 1.0)), 0.13, 0.018, "Mat_ToriiGoldAAA", {}, major_segs=16, minor_segs=6)
        scl.add_torus_ring(Vector((sx, -0.16, 2.72)), Vector((0.0, 0.0, 1.0)), 0.12, 0.018, "Mat_ToriiGoldAAA", {}, major_segs=16, minor_segs=6)
    scl.commit()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[main_obj, lantern_obj],
        target_min_tris=24000,
        target_max_tris=34000,
        disp_strength=0.0024,
        subsurf_overrides={"Torii_Gate_Main": 1, "Torii_Chochin_Lanterns": 1},
        emission_boosts=[("chochin", 2.8, None)],
        mat_comic_rules=[
            (["chochin"], {"ink": 0.44, "hatch": 0.16, "sss": 0.95}),
            (["washi", "shide"], {"ink": 0.72, "hatch": 0.34, "sss": 0.84}),
            (["gold"], {"ink": 0.86, "hatch": 0.34, "sss": 0.04}),
            (["granite", "stone"], {"ink": 0.94, "hatch": 0.70, "sss": 0.06}),
            (["vermilion", "lacquer"], {"ink": 0.88, "hatch": 0.50, "sss": 0.10}),
        ],
        asset_scale=2.6,
    )


def remaster_prop_drum_bridge() -> None:
    asset_name = "prop_drum_bridge"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    deck = _find_mesh(meshes, "Bridge_TimberDeck")
    rails = _find_mesh(meshes, "Bridge_VermilionRails")
    giboshi = _find_mesh(meshes, "Bridge_GoldenGiboshi")

    _make_procedural_material("Mat_BridgeDeckPlank", (0.20, 0.13, 0.08), (0.36, 0.24, 0.15), roughness=0.76, noise_scale=9.0)
    _make_procedural_material("Mat_BridgeLacquerAAA", (0.76, 0.10, 0.06), (0.92, 0.18, 0.09), roughness=0.28, metallic=0.06, noise_scale=12.0)
    _make_procedural_material("Mat_BridgeGiboshiGold", (0.92, 0.70, 0.18), (1.0, 0.88, 0.36), roughness=0.16, metallic=0.95, noise_scale=20.0)

    # 1. Individual beveled sculpted deck planks & structural arch ribs along Bridge_TimberDeck (Y in [-6.5..6.5])
    bm_d = bmesh.new()
    bm_d.from_mesh(deck.data)
    deck.data.materials.append(bpy.data.materials["Mat_BridgeDeckPlank"])
    plank_mi = len(deck.material_slots) - 1

    d_mn, d_mx = _mesh_local_bbox(deck)
    n_planks = 38
    for pi in range(n_planks):
        t = pi / (n_planks - 1)  # 0..1
        y = -6.25 + t * 12.5
        # Classic drum bridge parabolic arch profile matching reference deck (Z ~ 0.02 at ends -> 0.96 at crown)
        u = (t - 0.5) * 2.0  # -1..1
        z_arch = 0.96 - 0.96 * (u * u)
        slope = math.atan2(-1.92 * u / 6.25, 1.0)
        mat_p = (
            Matrix.Translation((0.0, y, z_arch))
            @ Euler((slope, 0.0, 0.0)).to_matrix().to_4x4()
            @ Matrix.Diagonal((3.82, 0.28, 0.075, 1.0))
        )
        ret = bmesh.ops.create_cube(bm_d, size=1.0, matrix=mat_p)
        vset = set(ret["verts"])
        edges = [e for e in bm_d.edges if e.verts[0] in vset and e.verts[1] in vset]
        bev = bmesh.ops.bevel(bm_d, geom=edges, offset=0.015, segments=1, affect="EDGES", clamp_overlap=True)
        for f in [f for f in bm_d.faces if all(v in vset for v in f.verts)] + bev.get("faces", []):
            f.material_index = plank_mi
            f.smooth = False
    bmesh.ops.recalc_face_normals(bm_d, faces=bm_d.faces)
    bm_d.to_mesh(deck.data)
    bm_d.free()
    deck.data.update()

    # 2. Ornate gilded collar rings & lotus-neck reliefs on Bridge_GoldenGiboshi finials
    g_islands = _extract_mesh_islands(giboshi)
    scg = SculptAdder(giboshi)
    for gc, grad, _ in g_islands[:16]:
        if grad.z < 0.08:
            continue
        # Turned brass decorative neck & lotus collar rings around each Giboshi finial
        scg.add_torus_ring(gc - Vector((0.0, 0.0, grad.z * 0.45)), Vector((0.0, 0.0, 1.0)), max(0.08, grad.x * 0.82), 0.022, "Mat_BridgeGiboshiGold", {}, major_segs=16, minor_segs=6)
        scg.add_torus_ring(gc + Vector((0.0, 0.0, grad.z * 0.12)), Vector((0.0, 0.0, 1.0)), max(0.07, grad.x * 0.68), 0.018, "Mat_BridgeGiboshiGold", {}, major_segs=16, minor_segs=6)
    scg.commit()

    # 3. Decorative sculpted lacquer rail brackets on Bridge_VermilionRails
    scr = SculptAdder(rails)
    for sx in (-2.04, 2.04):
        for ri in range(7):
            u = (ri / 6.0) * 2.0 - 1.0
            y = u * 5.6
            z = 0.96 - 0.96 * (u * u) + 0.52
            scr.add_torus_ring(Vector((sx, y, z)), Vector((0.0, 0.0, 1.0)), 0.12, 0.024, "Mat_BridgeLacquerAAA", {}, major_segs=12, minor_segs=5)
    scr.commit()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[deck, rails, giboshi],
        target_min_tris=28000,
        target_max_tris=38000,
        disp_strength=0.0018,
        subsurf_overrides={"Bridge_TimberDeck": 1, "Bridge_VermilionRails": 1, "Bridge_GoldenGiboshi": 1},
        mat_comic_rules=[
            (["gold", "giboshi"], {"ink": 0.86, "hatch": 0.34, "sss": 0.04}),
            (["vermilion", "lacquer"], {"ink": 0.88, "hatch": 0.48, "sss": 0.08}),
            (["cedar", "plank", "deck"], {"ink": 0.92, "hatch": 0.66, "sss": 0.08}),
        ],
        asset_scale=4.0,
    )


def remaster_prop_stone_lantern() -> None:
    asset_name = "prop_stone_lantern"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    granite = _find_mesh(meshes, "Lantern_Granite")
    core = _find_mesh(meshes, "Lantern_AmberCore")

    _make_procedural_material("Mat_ToroGraniteAAA", (0.30, 0.32, 0.30), (0.50, 0.52, 0.47), roughness=0.88, noise_scale=10.0, voronoi=True)
    _make_procedural_material("Mat_ToroMossAAA", (0.14, 0.32, 0.11), (0.28, 0.48, 0.16), roughness=0.90, noise_scale=14.0)
    _make_procedural_material("Mat_ToroWaxCandle", (0.94, 0.88, 0.72), (1.0, 0.96, 0.84), roughness=0.38, emission=(0.95, 0.62, 0.18), emission_strength=0.9)
    _make_procedural_material("Mat_ToroFlameCore", (1.0, 0.72, 0.18), (1.0, 0.96, 0.64), roughness=0.08, emission=(1.0, 0.72, 0.20), emission_strength=3.8)

    # 1. Intricate carved stone Toro details on Lantern_Granite (height Z=0..2.21)
    sc = SculptAdder(granite)
    # Carved lotus-petal pedestal ring (Chudai, Z=1.22) + stepped base molding (Kiso, Z=0.16)
    sc.add_torus_ring(Vector((0.0, 0.0, 0.18)), Vector((0.0, 0.0, 1.0)), 0.44, 0.068, "Mat_ToroGraniteAAA", {}, major_segs=6, minor_segs=8)
    sc.add_torus_ring(Vector((0.0, 0.0, 1.24)), Vector((0.0, 0.0, 1.0)), 0.36, 0.062, "Mat_ToroGraniteAAA", {}, major_segs=18, minor_segs=8, wave_amp=0.022, wave_freq=6)
    # 6 sculpted lotus petals cradling the firebox
    for pi in range(6):
        ang = math.tau * pi / 6.0
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        t = Vector((-math.sin(ang), math.cos(ang), 0.0))
        sc.add_armor_plate(Vector((d.x * 0.34, d.y * 0.34, 1.26)), d, t, 0.24, 0.20, 0.045, 0.035, "Mat_ToroGraniteAAA", {}, segs_u=3, segs_v=3)
        # 6 pierced firebox stone corner pillars (Hibukuro, Z=1.32..1.74)
        sc.add_tube(
            [Vector((d.x * 0.24, d.y * 0.24, 1.32)), Vector((d.x * 0.24, d.y * 0.24, 1.74))],
            [0.036, 0.034],
            "Mat_ToroGraniteAAA",
            [{}, {}],
            sides=6,
        )
        # 6 upturned curled corner scrolls (Warabite) on umbrella roof eaves (Kasa, Z=1.78)
        w0 = Vector((d.x * 0.46, d.y * 0.46, 1.77))
        w1 = Vector((d.x * 0.58, d.y * 0.58, 1.80))
        w2 = Vector((d.x * 0.62, d.y * 0.62, 1.88))
        sc.add_tube([w0, w1, w2], [0.045, 0.036, 0.024], "Mat_ToroGraniteAAA", [{}] * 3, sides=8)
    # Carved lotus-bud jewel finial (Hoju) at crown Z=2.14..2.38
    sc.add_torus_ring(Vector((0.0, 0.0, 2.08)), Vector((0.0, 0.0, 1.0)), 0.14, 0.028, "Mat_ToroGraniteAAA", {}, major_segs=16, minor_segs=6)
    sc.add_tube(
        [Vector((0.0, 0.0, 2.08)), Vector((0.0, 0.0, 2.18)), Vector((0.0, 0.0, 2.30)), Vector((0.0, 0.0, 2.40))],
        [0.10, 0.125, 0.068, 0.008],
        "Mat_ToroGraniteAAA",
        [{}] * 4,
        sides=12,
    )
    # Moss patches clinging to roof slopes & base
    rng = random.Random(504)
    for mi in range(6):
        ang = math.tau * mi / 6.0 + 0.5
        mc = Vector((math.cos(ang) * 0.32, math.sin(ang) * 0.32, 1.92))
        sc.add_faceted_orb(mc, 0.075, "Mat_ToroMossAAA", {}, segs=8, rings=6, fluting=0.14)
    sc.commit()

    # 2. Sculpted glowing candle pillar + flickering teardrop candle flame core inside firebox!
    scc = SculptAdder(core)
    scc.add_tube(
        [Vector((0.0, 0.0, 1.34)), Vector((0.0, 0.0, 1.48)), Vector((0.0, 0.0, 1.50))],
        [0.052, 0.048, 0.040],
        "Mat_ToroWaxCandle",
        [{}] * 3,
        sides=12,
    )
    scc.add_tube(
        [Vector((0.0, 0.0, 1.50)), Vector((0.0, 0.0, 1.56)), Vector((0.0, 0.0, 1.66)), Vector((0.0, 0.0, 1.72))],
        [0.022, 0.052, 0.028, 0.004],
        "Mat_ToroFlameCore",
        [{}] * 4,
        sides=12,
    )
    scc.commit()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[granite, core],
        target_min_tris=16000,
        target_max_tris=24000,
        disp_strength=0.0048,
        subsurf_overrides={"Lantern_Granite": 2, "Lantern_AmberCore": 2},
        emission_boosts=[("glowcore", 3.6, (1.0, 0.70, 0.20)), ("flamecore", 3.8, None), ("waxcandle", 0.9, None)],
        mat_comic_rules=[
            (["glow", "flame", "wax"], {"ink": 0.24, "hatch": 0.04, "sss": 0.95}),
            (["moss"], {"ink": 0.78, "hatch": 0.45, "sss": 0.42}),
            (["granite"], {"ink": 0.94, "hatch": 0.72, "sss": 0.08}),
        ],
        asset_scale=1.2,
    )


def remaster_prop_jizo_shrine() -> None:
    asset_name = "prop_jizo_shrine"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    candle_objs = [m for m in meshes if "candle" in m.name.lower()]
    main_objs = [m for m in meshes if m not in candle_objs]

    main_obj = _join_mesh_objects(main_objs, "JizoShrine_Structure")
    candles_obj = _join_mesh_objects(candle_objs, "JizoShrine_LanternCandles") if candle_objs else _create_empty_mesh_obj("JizoShrine_LanternCandles")

    _make_procedural_material("Mat_JizoGraniteAAA", (0.30, 0.31, 0.29), (0.50, 0.52, 0.46), roughness=0.88, noise_scale=11.0, voronoi=True)
    _make_procedural_material("Mat_JizoBibRedAAA", (0.76, 0.07, 0.06), (0.92, 0.15, 0.09), roughness=0.68, noise_scale=16.0)
    _make_procedural_material("Mat_JizoMossAAA", (0.14, 0.34, 0.11), (0.28, 0.50, 0.16), roughness=0.90, noise_scale=14.0)
    _make_procedural_material("Mat_JizoCandleFlame", (1.0, 0.74, 0.22), (1.0, 0.96, 0.65), roughness=0.10, emission=(1.0, 0.74, 0.22), emission_strength=3.8)
    _make_procedural_material("Mat_JizoCedarAAA", (0.14, 0.10, 0.07), (0.26, 0.19, 0.13), roughness=0.78, noise_scale=12.0)

    # 1. Sculpted lotus-petal stone pedestal, draped red yodarekake bib folds, offering river pebbles & roof rafters!
    sc = SculptAdder(main_obj)
    # 10 carved stone lotus petals forming Jizo's pedestal base (Z=0.34)
    for pi in range(10):
        ang = math.tau * pi / 10.0
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        t = Vector((-math.sin(ang), math.cos(ang), 0.0))
        sc.add_armor_plate(Vector((d.x * 0.24, d.y * 0.24, 0.36)), d, t, 0.16, 0.15, 0.036, 0.028, "Mat_JizoGraniteAAA", {}, segs_u=3, segs_v=3)
    # Draped red yodarekake cloth bib collar & bow tie cords around Jizo's neck (Z=0.98)
    sc.add_torus_ring(Vector((0.0, 0.0, 0.98)), Vector((0.0, 0.0, 1.0)), 0.125, 0.018, "Mat_JizoBibRedAAA", {}, major_segs=18, minor_segs=6)
    sc.add_armor_plate(Vector((0.0, -0.15, 0.86)), Vector((0.0, -0.95, -0.30)), Vector((1.0, 0.0, 0.0)), 0.28, 0.24, 0.018, 0.032, "Mat_JizoBibRedAAA", {}, segs_u=5, segs_v=4)
    # Stacked Japanese river offering stones (Sainokawara cairns) flanking the shrine base
    for side in (-1.0, 1.0):
        for k in range(3):
            r = 0.085 - k * 0.018
            sc.add_faceted_orb(Vector((side * 0.42, -0.44, 0.06 + k * 0.075)), r, "Mat_JizoGraniteAAA", {}, segs=10, rings=6)
        # Moss clusters on shrine plinth corners
        sc.add_faceted_orb(Vector((side * 0.46, 0.32, 0.16)), 0.095, "Mat_JizoMossAAA", {}, segs=8, rings=6, fluting=0.14)
    # Carved wooden ridge beam rafters under cedar canopy roof (Z=1.52)
    for rx in (-0.54, -0.27, 0.0, 0.27, 0.54):
        sc.add_tube([Vector((rx, -0.66, 1.48)), Vector((rx, 0.66, 1.48))], [0.024, 0.024], "Mat_JizoCedarAAA", [{}, {}], sides=6)
    sc.commit()

    # 2. Glowing offering candles with sculpted teardrop flames on JizoShrine_LanternCandles!
    scc = SculptAdder(candles_obj)
    for sx in (-0.26, 0.26):
        scc.add_tube(
            [Vector((sx, -0.34, 0.56)), Vector((sx, -0.34, 0.62)), Vector((sx, -0.34, 0.70))],
            [0.018, 0.028, 0.004],
            "Mat_JizoCandleFlame",
            [{}] * 3,
            sides=10,
        )
    scc.commit()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[main_obj, candles_obj],
        target_min_tris=18000,
        target_max_tris=26000,
        disp_strength=0.0030,
        subsurf_overrides={"JizoShrine_Structure": 1, "JizoShrine_LanternCandles": 2},
        emission_boosts=[("candle", 3.8, (1.0, 0.74, 0.22))],
        mat_comic_rules=[
            (["candle", "flame"], {"ink": 0.24, "hatch": 0.04, "sss": 0.94}),
            (["washi", "shide"], {"ink": 0.74, "hatch": 0.36, "sss": 0.84}),
            (["bib", "vermilion"], {"ink": 0.84, "hatch": 0.52, "sss": 0.42}),
            (["gold"], {"ink": 0.86, "hatch": 0.34, "sss": 0.04}),
            (["granite", "stone"], {"ink": 0.94, "hatch": 0.72, "sss": 0.06}),
        ],
        asset_scale=1.2,
    )


def remaster_prop_chochin_stand() -> None:
    asset_name = "prop_chochin_stand"
    _, meshes, _ = import_reference_glb(SRC_MODELS_DIR / f"{asset_name}.glb")
    _apply_object_transforms_static(meshes)

    lantern_objs = [m for m in meshes if "chochinglow" in m.name.lower()]
    frame_objs = [m for m in meshes if m not in lantern_objs]

    frame_obj = _join_mesh_objects(frame_objs, "ChochinStand_Frame")
    lantern_obj = _join_mesh_objects(lantern_objs, "ChochinStand_ChochinLantern") if lantern_objs else _create_empty_mesh_obj("ChochinStand_ChochinLantern")

    _make_procedural_material("Mat_ChochinRibBamboo", (0.14, 0.07, 0.04), (0.28, 0.14, 0.06), roughness=0.52, noise_scale=18.0)
    _make_procedural_material("Mat_ChochinRimLacquer", (0.04, 0.03, 0.04), (0.10, 0.08, 0.10), roughness=0.22, metallic=0.18, noise_scale=16.0)
    _make_procedural_material("Mat_ChochinGoldAAA", (0.90, 0.68, 0.18), (1.0, 0.86, 0.34), roughness=0.18, metallic=0.94, noise_scale=20.0)
    _make_procedural_material("Mat_ChochinCedarAAA", (0.14, 0.09, 0.06), (0.26, 0.17, 0.11), roughness=0.76, noise_scale=10.0)

    # 1. Sculpted horizontal bamboo rib rings, lacquered top/bottom collars & gilded hooks on EVERY chochin lantern!
    # Preserves original chochin_lantern kanji texture on UVSource while adding crisp 3D paper-rib silhouette!
    l_islands = _extract_mesh_islands(lantern_obj)
    scl = SculptAdder(lantern_obj)
    for lc, lrad, _ in l_islands:
        if lrad.z < 0.08:
            continue
        r_eq = max(0.10, (lrad.x + lrad.y) * 0.5)
        # 7 sculpted horizontal bamboo hoop ribs hugging the oval paper lantern curve
        for ri in range(7):
            u = (ri / 6.0) * 2.0 - 1.0  # -1..1
            z_r = lc.z + u * (lrad.z * 0.82)
            r_cur = r_eq * math.sqrt(max(0.25, 1.0 - 0.62 * u * u))
            scl.add_torus_ring(Vector((lc.x, lc.y, z_r)), Vector((0.0, 0.0, 1.0)), r_cur, 0.010, "Mat_ChochinRibBamboo", {}, major_segs=22, minor_segs=5)
        # Black-lacquered top & bottom caps + gilded bail hanging hook
        scl.add_torus_ring(Vector((lc.x, lc.y, lc.z + lrad.z * 0.94)), Vector((0.0, 0.0, 1.0)), r_eq * 0.56, 0.022, "Mat_ChochinRimLacquer", {}, major_segs=18, minor_segs=6)
        scl.add_torus_ring(Vector((lc.x, lc.y, lc.z - lrad.z * 0.94)), Vector((0.0, 0.0, 1.0)), r_eq * 0.52, 0.022, "Mat_ChochinRimLacquer", {}, major_segs=18, minor_segs=6)
        scl.add_torus_ring(Vector((lc.x, lc.y, lc.z + lrad.z * 1.12)), Vector((0.0, 1.0, 0.0)), 0.045, 0.008, "Mat_ChochinGoldAAA", {}, major_segs=12, minor_segs=5)
    scl.commit()

    # 2. Carved cedar timber mortise-and-tenon joinery collars, gilded crossbeam caps & stone base moldings on Frame
    scf = SculptAdder(frame_obj)
    for sx in (-1.12, 1.12):
        scf.add_torus_ring(Vector((sx, 0.0, 0.24)), Vector((0.0, 0.0, 1.0)), 0.16, 0.028, "Mat_ChochinGoldAAA", {}, major_segs=16, minor_segs=6)
        scf.add_torus_ring(Vector((sx, 0.0, 2.74)), Vector((0.0, 0.0, 1.0)), 0.14, 0.024, "Mat_ChochinGoldAAA", {}, major_segs=16, minor_segs=6)
        # Curved wooden bracket corbels supporting the top roof beam
        scf.add_tube(
            [Vector((sx, 0.0, 2.28)), Vector((sx * 0.85, 0.0, 2.52)), Vector((sx * 0.68, 0.0, 2.66))],
            [0.048, 0.042, 0.032],
            "Mat_ChochinCedarAAA",
            [{}] * 3,
            sides=8,
        )
    scf.commit()

    _standard_finish_pipeline(
        asset_name=asset_name,
        subdir="nature_props",
        arm=None,
        meshes=[frame_obj, lantern_obj],
        target_min_tris=20000,
        target_max_tris=28000,
        disp_strength=0.0020,
        subsurf_overrides={"ChochinStand_Frame": 1, "ChochinStand_ChochinLantern": 1},
        emission_boosts=[("chochinglow", 2.9, None)],
        mat_comic_rules=[
            (["chochinglow"], {"ink": 0.42, "hatch": 0.16, "sss": 0.96}),
            (["washi", "shide"], {"ink": 0.72, "hatch": 0.34, "sss": 0.84}),
            (["mask"], {"ink": 0.88, "hatch": 0.44, "sss": 0.28}),
            (["gold"], {"ink": 0.86, "hatch": 0.34, "sss": 0.04}),
            (["cedar", "lacquer", "granite"], {"ink": 0.92, "hatch": 0.64, "sss": 0.08}),
        ],
        asset_scale=1.6,
    )


# ===========================================================================
# Dispatch Table & CLI Runner
# ===========================================================================
JOBS: dict[str, tuple[str, callable]] = {
    # Part 1: 4 Mythic Yokai
    "yokai_oni": ("part1", remaster_yokai_oni),
    "yokai_tengu": ("part1", remaster_yokai_tengu),
    "yokai_kitsune": ("part1", remaster_yokai_kitsune),
    "yokai_kappa": ("part1", remaster_yokai_kappa),
    # Part 2: 5 Fauna & Sacred Wolf
    "animal_amaterasu_wolf": ("part2", remaster_animal_amaterasu_wolf),
    "animal_deer": ("part2", remaster_animal_deer),
    "animal_fox": ("part2", remaster_animal_fox),
    "animal_wolf": ("part2", remaster_animal_wolf),
    "animal_sheep": ("part2", remaster_animal_sheep),
    # Part 3: 4 Hero Trees (Spherical Normal Cloud Canopies)
    "tree_sakura": ("part3", remaster_tree_sakura),
    "tree_maple": ("part3", remaster_tree_maple),
    "tree_bamboo": ("part3", remaster_tree_bamboo),
    "tree_pine": ("part3", remaster_tree_pine),
    # Part 4: 3 Resources & 5 Valley Props
    "res_gold_mine": ("part4", remaster_res_gold_mine),
    "res_stone_mine": ("part4", remaster_res_stone_mine),
    "res_berry_bush": ("part4", remaster_res_berry_bush),
    "prop_torii_gate": ("part4", remaster_prop_torii_gate),
    "prop_drum_bridge": ("part4", remaster_prop_drum_bridge),
    "prop_stone_lantern": ("part4", remaster_prop_stone_lantern),
    "prop_jizo_shrine": ("part4", remaster_prop_jizo_shrine),
    "prop_chochin_stand": ("part4", remaster_prop_chochin_stand),
}


def main() -> None:
    argv = sys.argv
    args = argv[argv.index("--") + 1 :] if "--" in argv else []

    only: str | None = None
    batch: str = "all"
    i = 0
    while i < len(args):
        if args[i] == "--only" and i + 1 < len(args):
            only = args[i + 1]
            i += 2
        elif args[i] == "--batch" and i + 1 < len(args):
            batch = args[i + 1].lower()
            i += 2
        else:
            i += 1

    if only:
        if only not in JOBS:
            raise SystemExit(f"Unknown asset '{only}'. Valid: {list(JOBS.keys())}")
        selected = [only]
    elif batch == "all":
        selected = list(JOBS.keys())
    else:
        selected = [k for k, (b, _) in JOBS.items() if b == batch]
        if not selected:
            raise SystemExit(f"Unknown batch '{batch}'. Valid: all, part1, part2, part3, part4")

    t_all = time.perf_counter()
    print(f"=== Worker 3C: Remastering {len(selected)} asset(s) [batch={batch}, only={only}] ===", flush=True)
    for idx, name in enumerate(selected, start=1):
        t0 = time.perf_counter()
        print(f"\n[{idx}/{len(selected)}] >>> START {name} <<<", flush=True)
        _, fn = JOBS[name]
        fn()
        print(f"[{idx}/{len(selected)}] <<< DONE {name} in {time.perf_counter() - t0:.1f}s >>>", flush=True)

    print(f"\n=== Worker 3C Complete: {len(selected)} assets in {time.perf_counter() - t_all:.1f}s ===", flush=True)


if __name__ == "__main__":
    main()
