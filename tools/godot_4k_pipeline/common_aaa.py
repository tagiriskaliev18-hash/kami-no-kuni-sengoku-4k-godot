"""
Reusable Blender 5.3 AAA 4K Remaster Core for Kamis of Sengoku (Godot 4.7+).

Provides:
  1. Cycles OptiX / CUDA GPU setup on NVIDIA RTX 4060
  2. Reference .glb import + Armature / NLA / Blender 5.3 Action Slot preservation
  3. High-poly procedural bmesh sculpting primitives (spines, ribs, ribbons, mandalas,
     engraved orbs, taiko drums, serrated blades, wing struts/veins, armor crests)
  4. Unified non-overlapping UVMap atlas generation while preserving source UVSource
  5. AAA Catmull-Clark Subdivision + per-material 3D multi-octave sculpt displacement
     + exact LOD0 triangle budget calibration
  6. Secondary Physics Bone (Spring_*_01..03) injector + smooth vertex weight painter
  7. Cycles OptiX 4K (4096x4096) texture baker & NumPy compositor:
       albedo.png, normal.png (OpenGL +Y), orm.png (AO/R/M),
       comic_mask.png (Curvature/Ink/Hatch/SSS), emission.png
  8. 4-tier LOD generator (_LOD0, _LOD1, _LOD2, _LOD3) preserving gameplay mesh prefixes
  9. Lean glTF 2.0 (.glb) exporter with 512px WEBP fallback previews + NLA tracks
"""

from __future__ import annotations

import math
import os
import time
from pathlib import Path
from typing import Callable

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parents[2]
SRC_MODELS_DIR = ROOT / "game" / "public" / "assets" / "models"
OUT_GLB_ROOT = ROOT / "godot_remaster" / "assets" / "raw_glb"
OUT_TEX_ROOT = ROOT / "godot_remaster" / "assets" / "textures_4k"


# ---------------------------------------------------------------------------
# 1. Cycles OptiX GPU Setup
# ---------------------------------------------------------------------------
def setup_cycles_optix(scene: bpy.types.Scene) -> str:
    """Configure Cycles with OPTIX (fallback CUDA -> CPU) on RTX 4060."""
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    chosen = "CPU"
    for backend in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = backend
            prefs.get_devices()
            gpu_found = False
            for d in prefs.devices:
                if d.type == backend:
                    d.use = True
                    gpu_found = True
                else:
                    d.use = False
            if gpu_found:
                scene.cycles.device = "GPU"
                chosen = backend
                break
        except Exception:
            continue
    if chosen == "CPU":
        scene.cycles.device = "CPU"

    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.cycles.diffuse_bounces = 1
    scene.cycles.glossy_bounces = 0
    scene.cycles.transmission_bounces = 0
    scene.cycles.volume_bounces = 0
    scene.cycles.transparent_max_bounces = 2
    scene.cycles.ao_bounces = 1
    scene.cycles.ao_bounces_render = 1
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    scene.render.bake.use_pass_color = True
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.use_clear = True
    scene.render.bake.margin = 24
    scene.render.bake.margin_type = "EXTEND"
    scene.render.bake.target = "IMAGE_TEXTURES"
    print(f"[Cycles] Configured backend: {chosen} (device={scene.cycles.device})")
    return chosen


# ---------------------------------------------------------------------------
# 2. Reference GLB Import + NLA Preservation
# ---------------------------------------------------------------------------
def import_reference_glb(glb_path: Path) -> tuple[bpy.types.Object | None, list[bpy.types.Object], dict]:
    """Reset scene, import reference .glb, remove dummy bone Icosphere, audit structure."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))

    # Remove glTF importer's dummy Icosphere bone display shapes
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.parent is None and len(obj.material_slots) == 0 and "Icosphere" in obj.name:
            mesh_data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh_data and mesh_data.users == 0:
                bpy.data.meshes.remove(mesh_data)

    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    arm = armatures[0] if armatures else None
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    # Ensure every mesh has a clean name (avoid Cube.021 data name leaking)
    for m in meshes:
        if m.data.name.startswith("Cube"):
            m.data.name = m.name

    # Audit and lock NLA tracks + Blender 5.3 action slots
    nla_names = []
    if arm and arm.animation_data:
        ad = arm.animation_data
        # If there is an active action not yet in NLA, push it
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

        # Reset pose bones to rest pose for accurate rest-pose sculpting & baking
        for pb in arm.pose.bones:
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)

    info = {
        "armature_name": arm.name if arm else None,
        "armature_scale": tuple(arm.scale) if arm else (1.0, 1.0, 1.0),
        "orig_bones": [b.name for b in arm.data.bones] if arm else [],
        "orig_meshes": [m.name for m in meshes],
        "orig_tris": sum(len(m.data.polygons) for m in meshes),
        "orig_nla": sorted(set(nla_names)),
    }
    print(
        f"[Import] {glb_path.name}: arm={info['armature_name']} bones={len(info['orig_bones'])} "
        f"meshes={info['orig_meshes']} orig_tris={info['orig_tris']} nla={len(info['orig_nla'])}"
    )
    return arm, meshes, info


def set_active_and_select(objs: list[bpy.types.Object], active: bpy.types.Object | None = None) -> None:
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        if o and o.name in bpy.data.objects:
            o.select_set(True)
    if active and active.name in bpy.data.objects:
        bpy.context.view_layer.objects.active = active
    elif objs:
        bpy.context.view_layer.objects.active = objs[0]


def get_mesh_tri_count(obj: bpy.types.Object) -> int:
    me = obj.data
    tris = 0
    for p in me.polygons:
        tris += max(1, len(p.vertices) - 2)
    return tris


def get_bone_head_tail(arm: bpy.types.Object, bone_name: str) -> tuple[Vector, Vector]:
    b = arm.data.bones[bone_name]
    return b.head_local.copy(), b.tail_local.copy()


def find_bone_ci(arm: bpy.types.Object, candidates: list[str]) -> str | None:
    bones = arm.data.bones
    for c in candidates:
        if c in bones:
            return c
    lower_map = {b.name.lower(): b.name for b in bones}
    for c in candidates:
        if c.lower() in lower_map:
            return lower_map[c.lower()]
    return None


# ---------------------------------------------------------------------------
# 3. High-Poly Procedural BMesh Sculpting Primitives
# ---------------------------------------------------------------------------
def ensure_material(name: str, base_color=(0.5, 0.5, 0.5), roughness=0.4, metallic=0.0, emission=None, emission_strength=0.0) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
            bsdf.inputs["Roughness"].default_value = roughness
            bsdf.inputs["Metallic"].default_value = metallic
            if emission is not None:
                bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def _perp_frame(tangent: Vector) -> tuple[Vector, Vector]:
    t = tangent.normalized()
    up = Vector((0.0, 0.0, 1.0)) if abs(t.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    n = t.cross(up).normalized()
    b = t.cross(n).normalized()
    return n, b


def _ensure_mat_slot(mesh_obj: bpy.types.Object, mat: bpy.types.Material) -> int:
    for idx, sl in enumerate(mesh_obj.material_slots):
        if sl.material == mat:
            return idx
    mesh_obj.data.materials.append(mat)
    return len(mesh_obj.material_slots) - 1


class SculptAdder:
    """
    Accumulates crisp quad-based high-poly sculpted additions in a mesh's local space
    with per-vertex bone weights and material indices, then commits cleanly into target mesh.
    """

    def __init__(self, target_mesh: bpy.types.Object):
        self.target = target_mesh
        self.arm_to_mesh = target_mesh.matrix_local.inverted()
        self.bm = bmesh.new()
        self.bm.from_mesh(target_mesh.data)
        self.deform_layer = self.bm.verts.layers.deform.verify()
        self.uv_layer = self.bm.loops.layers.uv.verify()
        self.added_verts = 0

    def _to_local(self, pt: Vector) -> Vector:
        return self.arm_to_mesh @ pt

    def _vg_idx(self, bone_name: str) -> int:
        vg = self.target.vertex_groups.get(bone_name)
        if vg is None:
            vg = self.target.vertex_groups.new(name=bone_name)
        return vg.index

    def _mat_idx(self, mat_name: str, fallback_color=(0.5, 0.5, 0.5), roughness=0.35, metallic=0.2, emission=None, emission_strength=0.0) -> int:
        mat = bpy.data.materials.get(mat_name)
        if mat is None:
            mat = ensure_material(mat_name, fallback_color, roughness, metallic, emission, emission_strength)
        return _ensure_mat_slot(self.target, mat)

    def _assign_weights(self, v: bmesh.types.BMVert, weights: dict[str, float]) -> None:
        total = sum(w for w in weights.values() if w > 0.0)
        if total <= 1e-6:
            return
        dvert = v[self.deform_layer]
        for bname, w in weights.items():
            if w > 0.0:
                dvert[self._vg_idx(bname)] = w / total

    def add_tube(
        self,
        points: list[Vector],
        radii: list[float],
        mat_name: str,
        weights_per_pt: list[dict[str, float]],
        sides: int = 8,
        flatten: float = 1.0,
        cap_start: bool = True,
        cap_end: bool = True,
        ridge_amp: float = 0.0,
        ridge_freq: float = 0.0,
        twist: float = 0.0,
    ) -> None:
        """Build a quad-topology tapered/ridged sculpted tube (horn, spine, rib, vein, fang, claw, tendril)."""
        if len(points) < 2:
            return
        mat_i = self._mat_idx(mat_name)
        rings: list[list[bmesh.types.BMVert]] = []
        n_pts = len(points)
        prev_n: Vector | None = None

        for i, p in enumerate(points):
            if i == 0:
                tang = (points[1] - points[0]).normalized()
            elif i == n_pts - 1:
                tang = (points[-1] - points[-2]).normalized()
            else:
                tang = (points[i + 1] - points[i - 1]).normalized()
            if tang.length < 1e-6:
                tang = Vector((0.0, 0.0, 1.0))

            if prev_n is None:
                n_vec, b_vec = _perp_frame(tang)
            else:
                # Parallel transport frame to prevent twisting kinks
                n_vec = prev_n - tang * prev_n.dot(tang)
                if n_vec.length < 1e-5:
                    n_vec, b_vec = _perp_frame(tang)
                else:
                    n_vec.normalize()
                    b_vec = tang.cross(n_vec).normalized()
            prev_n = n_vec

            r_base = radii[i]
            t_param = i / max(1, n_pts - 1)
            ring: list[bmesh.types.BMVert] = []
            for s in range(sides):
                ang = (2.0 * math.pi * s / sides) + twist * t_param
                r_mod = r_base
                if ridge_amp > 0.0:
                    r_mod *= 1.0 + ridge_amp * math.cos(ang * ridge_freq + t_param * 6.0)
                offset = n_vec * (math.cos(ang) * r_mod) + b_vec * (math.sin(ang) * r_mod * flatten)
                v = self.bm.verts.new(p + offset)
                self._assign_weights(v, weights_per_pt[i])
                ring.append(v)
                self.added_verts += 1
            rings.append(ring)

        for i in range(n_pts - 1):
            r0, r1 = rings[i], rings[i + 1]
            v0 = i / max(1, n_pts - 1)
            v1 = (i + 1) / max(1, n_pts - 1)
            for s in range(sides):
                sn = (s + 1) % sides
                try:
                    f = self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                    f.material_index = mat_i
                    f.smooth = True
                    u0, u1 = s / sides, (s + 1) / sides
                    uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
                    for lp, uv in zip(f.loops, uvs):
                        lp[self.uv_layer].uv = uv
                except ValueError:
                    pass

        if cap_start and len(rings[0]) >= 3:
            c = self.bm.verts.new(points[0])
            self._assign_weights(c, weights_per_pt[0])
            for s in range(sides):
                sn = (s + 1) % sides
                try:
                    f = self.bm.faces.new((rings[0][sn], rings[0][s], c))
                    f.material_index = mat_i
                    f.smooth = True
                except ValueError:
                    pass

        if cap_end and len(rings[-1]) >= 3:
            tip_t = (points[-1] - points[-2]).normalized()
            c = self.bm.verts.new(points[-1] + tip_t * (radii[-1] * 0.4))
            self._assign_weights(c, weights_per_pt[-1])
            for s in range(sides):
                sn = (s + 1) % sides
                try:
                    f = self.bm.faces.new((rings[-1][s], rings[-1][sn], c))
                    f.material_index = mat_i
                    f.smooth = True
                except ValueError:
                    pass

    def add_ribbon(
        self,
        centers: list[Vector],
        widths: list[float],
        thickness: float,
        side_dirs: list[Vector],
        mat_name: str,
        weights_per_pt: list[dict[str, float]],
        width_segs: int = 4,
        wave_amp: float = 0.0,
    ) -> None:
        """Build a solid thick undulating quad ribbon (hagoromo silk, cloak, hair lock, tassel, flame)."""
        if len(centers) < 2:
            return
        mat_i = self._mat_idx(mat_name)
        n_pts = len(centers)
        top_grid: list[list[bmesh.types.BMVert]] = []
        bot_grid: list[list[bmesh.types.BMVert]] = []

        for i in range(n_pts):
            p = centers[i]
            tang = (centers[min(n_pts - 1, i + 1)] - centers[max(0, i - 1)]).normalized()
            side = side_dirs[i].normalized()
            normal = tang.cross(side)
            if normal.length < 1e-5:
                side, normal = _perp_frame(tang)
            else:
                normal.normalize()
                side = normal.cross(tang).normalized()
            w = widths[i]
            t_param = i / max(1, n_pts - 1)
            row_t: list[bmesh.types.BMVert] = []
            row_b: list[bmesh.types.BMVert] = []
            for j in range(width_segs + 1):
                u = (j / width_segs) * 2.0 - 1.0  # -1..1
                # Subtle pleat/wave cross-section for AAA fabric richness
                pleat = math.sin(u * math.pi * 2.0 + t_param * 4.0) * wave_amp + (1.0 - u * u) * thickness * 0.35
                half_t = thickness * (0.45 + 0.55 * (1.0 - abs(u) * 0.6))
                pos_t = p + side * (u * w * 0.5) + normal * (pleat + half_t)
                pos_b = p + side * (u * w * 0.5) + normal * (pleat - half_t)
                vt = self.bm.verts.new(pos_t)
                vb = self.bm.verts.new(pos_b)
                self._assign_weights(vt, weights_per_pt[i])
                self._assign_weights(vb, weights_per_pt[i])
                row_t.append(vt)
                row_b.append(vb)
                self.added_verts += 2
            top_grid.append(row_t)
            bot_grid.append(row_b)

        def make_quad(verts, uvs):
            try:
                f = self.bm.faces.new(verts)
                f.material_index = mat_i
                f.smooth = True
                for lp, uv in zip(f.loops, uvs):
                    lp[self.uv_layer].uv = uv
            except ValueError:
                pass

        for i in range(n_pts - 1):
            v0 = i / (n_pts - 1)
            v1 = (i + 1) / (n_pts - 1)
            for j in range(width_segs):
                u0 = j / width_segs
                u1 = (j + 1) / width_segs
                make_quad(
                    (top_grid[i][j], top_grid[i][j + 1], top_grid[i + 1][j + 1], top_grid[i + 1][j]),
                    [(u0, v0), (u1, v0), (u1, v1), (u0, v1)],
                )
                make_quad(
                    (bot_grid[i][j + 1], bot_grid[i][j], bot_grid[i + 1][j], bot_grid[i + 1][j + 1]),
                    [(u1, v0), (u0, v0), (u0, v1), (u1, v1)],
                )
            # Side edges
            make_quad(
                (bot_grid[i][0], top_grid[i][0], top_grid[i + 1][0], bot_grid[i + 1][0]),
                [(0, v0), (0.05, v0), (0.05, v1), (0, v1)],
            )
            make_quad(
                (top_grid[i][-1], bot_grid[i][-1], bot_grid[i + 1][-1], top_grid[i + 1][-1]),
                [(0.95, v0), (1, v0), (1, v1), (0.95, v1)],
            )
        # End caps
        for j in range(width_segs):
            make_quad(
                (bot_grid[0][j], bot_grid[0][j + 1], top_grid[0][j + 1], top_grid[0][j]),
                [(0, 0), (1, 0), (1, 1), (0, 1)],
            )
            make_quad(
                (top_grid[-1][j], top_grid[-1][j + 1], bot_grid[-1][j + 1], bot_grid[-1][j]),
                [(0, 0), (1, 0), (1, 1), (0, 1)],
            )

    def add_faceted_orb(
        self,
        center: Vector,
        radius: float,
        mat_name: str,
        weights: dict[str, float],
        segs: int = 16,
        rings: int = 10,
        fluting: float = 0.0,
    ) -> None:
        """Build a sculpted UV sphere / faceted crystal orb / solar sphere."""
        mat_i = self._mat_idx(mat_name)
        ret = bmesh.ops.create_uvsphere(
            self.bm,
            u_segments=segs,
            v_segments=rings,
            radius=radius,
            matrix=Matrix.Translation(center),
        )
        verts = ret["verts"]
        for v in verts:
            if fluting != 0.0:
                rel = v.co - center
                ang = math.atan2(rel.y, rel.x)
                lat = rel.z / max(radius, 1e-5)
                scale = 1.0 + fluting * math.cos(ang * 8.0) * (1.0 - lat * lat)
                v.co = center + rel * scale
            self._assign_weights(v, weights)
            self.added_verts += 1
        vset = set(verts)
        for f in self.bm.faces:
            if all(v in vset for v in f.verts):
                f.material_index = mat_i
                f.smooth = True

    def add_torus_ring(
        self,
        center: Vector,
        axis: Vector,
        major_r: float,
        minor_r: float,
        mat_name: str,
        weights: dict[str, float],
        major_segs: int = 32,
        minor_segs: int = 8,
        wave_amp: float = 0.0,
        wave_freq: int = 8,
    ) -> None:
        """Build an ornate sculpted ring / halo rim / braided shimenawa rope / drum hoop."""
        mat_i = self._mat_idx(mat_name)
        ax = axis.normalized()
        u_dir, v_dir = _perp_frame(ax)
        rings: list[list[bmesh.types.BMVert]] = []
        for i in range(major_segs):
            th = 2.0 * math.pi * i / major_segs
            rad_dir = u_dir * math.cos(th) + v_dir * math.sin(th)
            r_maj = major_r + wave_amp * math.sin(th * wave_freq)
            ring_c = center + rad_dir * r_maj
            ring: list[bmesh.types.BMVert] = []
            for j in range(minor_segs):
                ph = 2.0 * math.pi * j / minor_segs
                r_min = minor_r * (1.0 + 0.14 * math.sin(th * wave_freq * 2 + ph * 2) if wave_amp > 0 else 1.0)
                pos = ring_c + rad_dir * (math.cos(ph) * r_min) + ax * (math.sin(ph) * r_min)
                v = self.bm.verts.new(pos)
                self._assign_weights(v, weights)
                ring.append(v)
                self.added_verts += 1
            rings.append(ring)

        for i in range(major_segs):
            r0 = rings[i]
            r1 = rings[(i + 1) % major_segs]
            for j in range(minor_segs):
                jn = (j + 1) % minor_segs
                try:
                    f = self.bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
                    f.material_index = mat_i
                    f.smooth = True
                except ValueError:
                    pass

    def add_armor_plate(
        self,
        center: Vector,
        normal: Vector,
        tangent: Vector,
        width: float,
        height: float,
        thickness: float,
        curve: float,
        mat_name: str,
        weights: dict[str, float],
        segs_u: int = 4,
        segs_v: int = 4,
    ) -> None:
        """Build a curved beveled lamellar armor plate / scale crest / sode plate."""
        n = normal.normalized()
        t = (tangent - n * tangent.dot(n)).normalized()
        b = n.cross(t).normalized()
        centers = []
        widths = []
        sides = []
        w_list = []
        for i in range(segs_v + 1):
            v = (i / segs_v) - 0.5  # -0.5..0.5
            arch = (0.25 - v * v) * curve * 4.0
            c = center + b * (v * height) + n * arch
            taper = 1.0 - 0.22 * abs(v * 2.0)
            centers.append(c)
            widths.append(width * taper)
            sides.append(t)
            w_list.append(weights)
        self.add_ribbon(centers, widths, thickness, sides, mat_name, w_list, width_segs=segs_u, wave_amp=thickness * 0.15)

    def commit(self) -> int:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(self.target.data)
        self.bm.free()
        self.target.data.update()
        return self.added_verts


# ---------------------------------------------------------------------------
# 4. Preserve Source UVs -> Unified Clean Non-Overlapping UVMap Atlas
# ---------------------------------------------------------------------------
def preserve_source_uvs_and_wire_materials(meshes: list[bpy.types.Object]) -> None:
    """
    Rename existing UV layer to 'UVSource' on all meshes and connect ShaderNodeUVMap('UVSource')
    to every TEX_IMAGE node in all existing materials so source textures remain 100% intact
    when we generate the new unified non-overlapping 'UVMap'.
    """
    for m in meshes:
        uvs = m.data.uv_layers
        if not uvs:
            uvs.new(name="UVSource")
        elif "UVSource" not in uvs:
            uvs[0].name = "UVSource"
        uvs["UVSource"].active_render = True

    visited_mats = set()
    for m in meshes:
        for sl in m.material_slots:
            mat = sl.material
            if not mat or mat.name in visited_mats or not mat.node_tree:
                continue
            visited_mats.add(mat.name)
            nt = mat.node_tree
            uv_node = None
            for node in list(nt.nodes):
                if node.type == "TEX_IMAGE":
                    vec_in = node.inputs.get("Vector")
                    if vec_in is not None and not vec_in.is_linked:
                        if uv_node is None:
                            uv_node = nt.nodes.new("ShaderNodeUVMap")
                            uv_node.uv_map = "UVSource"
                            uv_node.location = (node.location.x - 240, node.location.y)
                        nt.links.new(uv_node.outputs["UV"], vec_in)
                    elif vec_in is not None and vec_in.is_linked:
                        # Check if upstream is a Mapping node without UVMap input
                        up = vec_in.links[0].from_node
                        if up.type == "MAPPING" and not up.inputs["Vector"].is_linked:
                            if uv_node is None:
                                uv_node = nt.nodes.new("ShaderNodeUVMap")
                                uv_node.uv_map = "UVSource"
                                uv_node.location = (up.location.x - 240, up.location.y)
                            nt.links.new(uv_node.outputs["UV"], up.inputs["Vector"])
                        elif up.type == "UVMAP":
                            up.uv_map = "UVSource"


def convert_tris_to_quads(meshes: list[bpy.types.Object]) -> None:
    """Weld disconnected glTF seam vertices (preserving loop UVSource!), fix outward normals, convert tris to quads."""
    for m in meshes:
        bm = bmesh.new()
        bm.from_mesh(m.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.join_triangles(
            bm,
            faces=bm.faces,
            cmp_seam=False,
            cmp_sharp=False,
            cmp_uvs=False,
            cmp_vcols=False,
            cmp_materials=True,
            angle_face_threshold=math.radians(45.0),
            angle_shape_threshold=math.radians(45.0),
        )
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(m.data)
        bm.free()
        m.data.validate(verbose=False)
        m.data.update()


def build_unified_uv_atlas(meshes: list[bpy.types.Object], angle_deg: float = 78.0, margin: float = 0.001) -> float:
    """
    Create a brand-new unified non-overlapping 'UVMap' across ALL contract meshes of an asset
    simultaneously with high-density CONCAVE island packing (zero overlap across all meshes!).
    Returns measured UV island coverage ratio in [0, 1].
    """
    t0 = time.perf_counter()
    for m in meshes:
        uvs = m.data.uv_layers
        if "UVMap" in uvs:
            uvs.remove(uvs["UVMap"])
        new_uv = uvs.new(name="UVMap")
        uvs.active = new_uv
        new_uv.active = True
        new_uv.active_render = False  # keep UVSource for source sampling until after bake!

    bpy.context.scene.tool_settings.use_uv_select_sync = True
    # Multi-object Edit Mode packs ALL meshes together into [0,1]x[0,1] without overlap!
    set_active_and_select(meshes, active=meshes[0])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(angle_deg),
        island_margin=0.0,
        area_weight=0.15,
        correct_aspect=True,
        scale_to_bounds=True,
    )
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(
        rotate=True,
        rotate_method="ANY",
        scale=True,
        margin=margin,
        margin_method="ADD",
        shape_method="CONCAVE",
    )
    bpy.ops.object.mode_set(mode="OBJECT")

    # Measure UV coverage area
    total_uv_area = 0.0
    for m in meshes:
        me = m.data
        uv_layer = me.uv_layers["UVMap"].data
        for poly in me.polygons:
            li = poly.loop_indices
            if len(li) < 3:
                continue
            p0 = uv_layer[li[0]].uv
            for k in range(1, len(li) - 1):
                p1 = uv_layer[li[k]].uv
                p2 = uv_layer[li[k + 1]].uv
                total_uv_area += 0.5 * abs((p1.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (p1.y - p0.y))

    print(
        f"[UV Atlas] Packed {len(meshes)} meshes into unified UVMap in {time.perf_counter()-t0:.1f}s | "
        f"UV area={total_uv_area:.3f}",
        flush=True,
    )
    return total_uv_area


# ---------------------------------------------------------------------------
# 5. AAA Subdivision + Procedural 3D Sculpt Displacement + Budget Calibration
# ---------------------------------------------------------------------------
def _material_sculpt_profile(mat_name: str) -> tuple[str, float, float]:
    """
    Return (pattern_type, frequency_mult, amplitude_mult) for 3D vertex sculpt displacement
    based on semantic material name so scales, armor, silk, stone, and flesh displace authentically.
    """
    ml = mat_name.lower()
    if any(k in ml for k in ("eye", "pupil", "orb", "halo", "flare", "flame", "bladeflame", "fire")):
        return ("none", 0.0, 0.0)
    if any(k in ml for k in ("scale", "belly", "chitin")):
        return ("scales", 22.0, 1.0)
    if any(k in ml for k in ("obsidian", "magma", "volcanic", "horn", "rock", "stone", "claw")):
        return ("volcanic", 14.0, 1.15)
    if any(k in ml for k in ("lacquer", "gold", "steel", "iron", "armor", "mandala")):
        return ("lamellar", 18.0, 0.55)
    if any(k in ml for k in ("kimono", "silk", "hagoromo", "robe", "cloth", "obi", "kesa", "crimson", "parch")):
        return ("fabric", 12.0, 0.80)
    if any(k in ml for k in ("wing",)):
        return ("veins", 16.0, 0.65)
    if any(k in ml for k in ("sinew", "skin", "throat", "fang", "bone", "ivory")):
        return ("organic", 15.0, 0.55)
    if any(k in ml for k in ("mane", "hair", "smoke", "tendril", "shimenawa")):
        return ("strands", 20.0, 0.90)
    if any(k in ml for k in ("wood", "drum", "mask")):
        return ("carved", 16.0, 0.45)
    return ("organic", 14.0, 0.40)


def apply_subsurf_and_sculpt(
    meshes: list[bpy.types.Object],
    target_min_tris: int,
    target_max_tris: int,
    disp_strength: float = 0.0045,
    subsurf_levels_override: dict[str, int] | None = None,
) -> int:
    """
    Apply Catmull-Clark Subdivision Surface (preserving Armature, Vertex Groups, and UVs),
    apply fast vectorized NumPy multi-octave 3D sculpt displacement tailored per material,
    and calibrate total LOD0 triangle count strictly inside [target_min_tris, target_max_tris].
    """
    t0 = time.perf_counter()
    overrides = subsurf_levels_override or {}

    # Compute overall bounding radius in local space for scale-invariant displacement
    all_pts = []
    for m in meshes:
        for c in m.bound_box:
            all_pts.append(Vector(c))
    mn = Vector((min(p.x for p in all_pts), min(p.y for p in all_pts), min(p.z for p in all_pts)))
    mx = Vector((max(p.x for p in all_pts), max(p.y for p in all_pts), max(p.z for p in all_pts)))
    bbox_diag = max((mx - mn).length, 0.5)

    # First pass: Catmull-Clark Subdivision Surface (placed BEFORE Armature modifier!)
    for m in meshes:
        set_active_and_select([m], active=m)
        arm_mod = next((md for md in m.modifiers if md.type == "ARMATURE"), None)
        arm_target = arm_mod.object if arm_mod else None
        if arm_mod:
            m.modifiers.remove(arm_mod)

        lv = overrides.get(m.name, 1)
        # Small meshes like MaidenSkirt (296 tris) benefit from level 2 for silky kimono pleats!
        cur_tris = get_mesh_tri_count(m)
        if m.name not in overrides and cur_tris < 1500:
            lv = 2

        if lv > 0:
            sub = m.modifiers.new(name="AAA_Subsurf", type="SUBSURF")
            sub.subdivision_type = "CATMULL_CLARK"
            sub.levels = lv
            sub.render_levels = lv
            sub.uv_smooth = "PRESERVE_BOUNDARIES"
            sub.boundary_smooth = "PRESERVE_CORNERS"
            bpy.ops.object.modifier_apply(modifier=sub.name)

        # Smooth shading across all high-poly faces
        me = m.data
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))

        # Re-attach Armature modifier cleanly
        if arm_target:
            new_arm = m.modifiers.new(name="Armature", type="ARMATURE")
            new_arm.object = arm_target

    # Check total tris; if below target_min_tris, subdivide largest mesh one more level
    total_tris = sum(get_mesh_tri_count(m) for m in meshes)
    while total_tris < target_min_tris:
        largest = max(meshes, key=get_mesh_tri_count)
        set_active_and_select([largest], active=largest)
        arm_mod = next((md for md in largest.modifiers if md.type == "ARMATURE"), None)
        arm_target = arm_mod.object if arm_mod else None
        if arm_mod:
            largest.modifiers.remove(arm_mod)
        sub = largest.modifiers.new(name="AAA_Subsurf_Boost", type="SUBSURF")
        sub.subdivision_type = "CATMULL_CLARK"
        sub.levels = 1
        sub.render_levels = 1
        sub.uv_smooth = "PRESERVE_BOUNDARIES"
        bpy.ops.object.modifier_apply(modifier=sub.name)
        largest.data.polygons.foreach_set("use_smooth", [True] * len(largest.data.polygons))
        if arm_target:
            new_arm = largest.modifiers.new(name="Armature", type="ARMATURE")
            new_arm.object = arm_target
        total_tris = sum(get_mesh_tri_count(m) for m in meshes)
        if total_tris > target_max_tris * 4:
            break

    # Vectorized 3D multi-octave sculpt displacement per material BEFORE exact budget calibration!
    amp_world = bbox_diag * disp_strength
    for m in meshes:
        me = m.data
        n_verts = len(me.vertices)
        if n_verts == 0:
            continue
        coords = np.empty(n_verts * 3, dtype=np.float32)
        normals = np.empty(n_verts * 3, dtype=np.float32)
        me.vertices.foreach_get("co", coords)
        me.vertices.foreach_get("normal", normals)
        coords = coords.reshape((-1, 3))
        normals = normals.reshape((-1, 3))

        # Determine dominant material per vertex
        v_mat = np.zeros(n_verts, dtype=np.int32)
        for poly in me.polygons:
            mi = poly.material_index
            for vi in poly.vertices:
                v_mat[vi] = mi

        # Normalize coordinates to bbox for scale-consistent frequencies
        p = (coords - np.array([mn.x, mn.y, mn.z], dtype=np.float32)) / bbox_diag
        disp = np.zeros(n_verts, dtype=np.float32)

        for mi, slot in enumerate(m.material_slots):
            mname = slot.material.name if slot.material else ""
            pat, freq, amult = _material_sculpt_profile(mname)
            if pat == "none" or amult <= 0.0:
                continue
            mask = v_mat == mi
            if not np.any(mask):
                continue
            q = p[mask]
            x, y, z = q[:, 0], q[:, 1], q[:, 2]
            if pat == "scales":
                # Overlapping imbricated dragon/chitin scale ridges
                row = z * freq * 2.2
                col = (x + y * 0.7) * freq * 1.9 + np.floor(row) * 0.5
                d = (np.sin(row * math.pi) * 0.55 + np.cos(col * math.pi * 2.0) * 0.45)
                d = np.abs(d) ** 0.8 - 0.5
            elif pat == "volcanic":
                # Craggy obsidian ridges & fractured lava fissures
                n1 = np.sin(x * freq * 3.1 + np.cos(z * freq * 2.7)) * np.cos(y * freq * 2.9 + z * freq * 1.9)
                n2 = np.sin((x + y) * freq * 6.3 - z * freq * 5.1)
                d = (1.0 - np.abs(n1)) * 0.75 + n2 * 0.25 - 0.45
            elif pat == "lamellar":
                # Horizontal samurai o-yoroi lamellar lacing grooves + subtle hammered dimples
                d = np.sin(z * freq * 4.2) * 0.65 + np.sin(x * freq * 5.5) * np.cos(y * freq * 5.5) * 0.35
            elif pat == "fabric":
                # Flowing kimono/silk vertical drapery pleats & subtle weave
                d = np.sin(x * freq * 3.8 + z * freq * 1.2) * 0.65 + np.cos(y * freq * 3.4 - z * freq * 1.5) * 0.35
            elif pat == "veins":
                # Branching organic wing membrane veins
                d = np.exp(-((np.sin(x * freq * 2.5 + z * freq * 1.8)) ** 2) * 8.0) - 0.25
            elif pat == "strands":
                # Wild sweeping mane/smoke locks
                d = np.sin((x * 1.4 - y * 0.8) * freq * 3.6 + np.sin(z * freq * 1.4) * 2.0)
            elif pat == "carved":
                # Crisp carved lacquer / mask / taiko ridges
                d = np.sin(z * freq * 2.4 + x * freq * 2.4) * 0.5 + np.cos((x - y) * freq * 4.2) * 0.5
            else:  # organic musculature & sinew
                d = np.sin(z * freq * 2.8 + y * freq * 1.6) * np.cos(x * freq * 2.6)

            disp[mask] = d * (amp_world * amult)

        coords += normals * disp[:, None]
        me.vertices.foreach_set("co", coords.ravel())
        me.update()

    # Exact LOD0 budget calibration if above target_max_tris
    total_tris = sum(get_mesh_tri_count(m) for m in meshes)
    target_mid = int(0.5 * (target_min_tris + target_max_tris))
    if total_tris > target_max_tris:
        ratio = target_mid / float(total_tris)
        for m in meshes:
            # Don't crush small secondary contract meshes
            ct = get_mesh_tri_count(m)
            if ct < 2500:
                continue
            set_active_and_select([m], active=m)
            arm_mod = next((md for md in m.modifiers if md.type == "ARMATURE"), None)
            arm_target = arm_mod.object if arm_mod else None
            if arm_mod:
                m.modifiers.remove(arm_mod)
            dec = m.modifiers.new(name="AAA_Calibrate", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = max(0.25, min(0.99, ratio))
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)
            m.data.polygons.foreach_set("use_smooth", [True] * len(m.data.polygons))
            if arm_target:
                new_arm = m.modifiers.new(name="Armature", type="ARMATURE")
                new_arm.object = arm_target
        total_tris = sum(get_mesh_tri_count(m) for m in meshes)

    print(
        f"[Sculpt AAA] Total LOD0 tris={total_tris:,} (target {target_min_tris:,}..{target_max_tris:,}) "
        f"in {time.perf_counter()-t0:.1f}s"
    )
    return total_tris


# ---------------------------------------------------------------------------
# 6. Secondary Physics Bone Injector (Spring_*_01..03) + Smooth Weight Painter
# ---------------------------------------------------------------------------
def add_helper_bone(arm: bpy.types.Object, bone_name: str, parent_name: str, offset: Vector = Vector((0, 0, 0.05))) -> None:
    """Add a gameplay-contract helper bone (e.g., 'Head' child of 'head' on Onijutsu)."""
    if bone_name in arm.data.bones:
        return
    set_active_and_select([arm], active=arm)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    parent_eb = eb.get(parent_name)
    if parent_eb is None:
        bpy.ops.object.mode_set(mode="OBJECT")
        return
    nb = eb.new(bone_name)
    nb.head = parent_eb.head.copy()
    nb.tail = parent_eb.tail.copy() if (parent_eb.tail - parent_eb.head).length > 1e-4 else (parent_eb.head + offset)
    nb.parent = parent_eb
    nb.use_connect = False
    nb.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"[Rig] Added contract helper bone '{bone_name}' -> parent '{parent_name}'")


def inject_spring_chains(
    arm: bpy.types.Object,
    meshes: list[bpy.types.Object],
    chains: list[dict],
) -> list[str]:
    """
    Inject hierarchical Spring_*_01..NN secondary physics bone chains into Armature and paint
    smooth distance-weighted vertex groups onto matching mesh vertices for Godot SpringBoneSimulator3D.

    Each chain dict:
      {
        "prefix": "Spring_Cloak_L",
        "parent": "Cloak1",
        "points": [Vector, Vector, Vector, Vector],  # N+1 points -> N bones (_01.._0N)
        "radius": 0.45,                               # influence radius in armature local space
        "blend": 0.72,                                # max weight transfer at chain tip (0..1)
        "target_meshes": ["Shiro_Rider_Regalia"],     # optional list of mesh names (None = all)
        "mat_keywords": ["crimson", "cloth"],         # optional material filter
      }
    """
    added_bones: list[str] = []
    set_active_and_select([arm], active=arm)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones

    chain_defs: list[tuple[dict, list[tuple[str, Vector, Vector]]]] = []
    for ch in chains:
        pts: list[Vector] = [Vector(p) for p in ch["points"]]
        parent_name = find_bone_ci(arm, [ch["parent"]] if isinstance(ch["parent"], str) else ch["parent"])
        parent_eb = eb.get(parent_name) if parent_name else None
        segs: list[tuple[str, Vector, Vector]] = []
        prev_eb = parent_eb
        for idx in range(len(pts) - 1):
            bname = f"{ch['prefix']}_{idx + 1:02d}"
            if bname in eb:
                eb.remove(eb[bname])
            nb = eb.new(bname)
            nb.head = pts[idx].copy()
            nb.tail = pts[idx + 1].copy()
            if (nb.tail - nb.head).length < 1e-4:
                nb.tail = nb.head + Vector((0.0, 0.05, -0.05))
            if prev_eb is not None:
                nb.parent = prev_eb
                nb.use_connect = idx > 0
            nb.use_deform = True
            prev_eb = nb
            added_bones.append(bname)
            segs.append((bname, pts[idx].copy(), pts[idx + 1].copy()))
        chain_defs.append((ch, segs))

    bpy.ops.object.mode_set(mode="OBJECT")

    # Paint smooth distance-weighted vertex groups onto target meshes
    for ch, segs in chain_defs:
        radius = float(ch.get("radius", 0.35))
        max_blend = float(ch.get("blend", 0.75))
        t_mesh_names = ch.get("target_meshes")
        mat_kws = [k.lower() for k in ch.get("mat_keywords", [])]
        n_segs = len(segs)

        for m in meshes:
            if t_mesh_names and m.name not in t_mesh_names:
                continue
            me = m.data
            # Determine eligible vertices by material keyword (if specified)
            eligible = None
            if mat_kws:
                mat_ok = {
                    i
                    for i, sl in enumerate(m.material_slots)
                    if sl.material and any(kw in sl.material.name.lower() for kw in mat_kws)
                }
                if mat_ok:
                    eligible = set()
                    for poly in me.polygons:
                        if poly.material_index in mat_ok:
                            eligible.update(poly.vertices)

            # Pre-create vertex groups
            vgs = []
            for bname, _, _ in segs:
                vg = m.vertex_groups.get(bname)
                if vg is None:
                    vg = m.vertex_groups.new(name=bname)
                vgs.append(vg)

            painted = 0
            mloc = m.matrix_local
            for v in me.vertices:
                if eligible is not None and v.index not in eligible:
                    continue
                co = mloc @ v.co
                # Find closest point along each bone segment
                best_d = 1e9
                best_seg = -1
                best_t = 0.0
                for si, (_, p0, p1) in enumerate(segs):
                    ab = p1 - p0
                    ab_len2 = ab.length_squared
                    t = max(0.0, min(1.0, (co - p0).dot(ab) / max(ab_len2, 1e-8)))
                    proj = p0 + ab * t
                    d = (co - proj).length
                    if d < best_d:
                        best_d = d
                        best_seg = si
                        best_t = t

                if best_d >= radius or best_seg < 0:
                    continue

                falloff = 1.0 - (best_d / radius)
                falloff = falloff * falloff * (3.0 - 2.0 * falloff)  # smoothstep
                # Increase spring flexibility along chain from root (01) to tip (03)
                chain_prog = (best_seg + best_t) / max(1.0, float(n_segs))
                transfer = max_blend * falloff * (0.35 + 0.65 * chain_prog)
                if transfer < 0.02:
                    continue

                # Snapshot existing weights before mutating vertex groups
                existing = [(g.group, g.weight) for g in v.groups]
                for g_idx, old_w in existing:
                    m.vertex_groups[g_idx].add([v.index], old_w * (1.0 - transfer), "REPLACE")

                # Smoothly split transfer weight between adjacent Spring segments for silky bending
                if best_t > 0.65 and best_seg + 1 < n_segs:
                    w_next = (best_t - 0.65) / 0.35 * 0.5
                    vgs[best_seg].add([v.index], transfer * (1.0 - w_next), "ADD")
                    vgs[best_seg + 1].add([v.index], transfer * w_next, "ADD")
                elif best_t < 0.35 and best_seg > 0:
                    w_prev = (0.35 - best_t) / 0.35 * 0.5
                    vgs[best_seg].add([v.index], transfer * (1.0 - w_prev), "ADD")
                    vgs[best_seg - 1].add([v.index], transfer * w_prev, "ADD")
                else:
                    vgs[best_seg].add([v.index], transfer, "ADD")
                painted += 1

            # Prune to top-4 bone influences per vertex & normalize cleanly (zero glTF 4-joint warnings!)
            if painted > 0:
                for v in me.vertices:
                    existing = [(g.group, g.weight) for g in v.groups if g.weight > 1e-5]
                    if not existing:
                        continue
                    if len(existing) > 4:
                        existing.sort(key=lambda pair: pair[1], reverse=True)
                        drop = existing[4:]
                        existing = existing[:4]
                        for g_idx, _ in drop:
                            m.vertex_groups[g_idx].remove([v.index])
                    tot = sum(w for _, w in existing)
                    if tot > 1e-5 and (abs(tot - 1.0) > 1e-3 or len(v.groups) > 4):
                        for g_idx, w in existing:
                            m.vertex_groups[g_idx].add([v.index], w / tot, "REPLACE")

    print(f"[Spring Rig] Injected {len(added_bones)} Spring bones: {added_bones}")
    return added_bones


# ---------------------------------------------------------------------------
# 7. AAA Shader Enrichment + Cycles OptiX 4K Texture Baking Engine
# ---------------------------------------------------------------------------
def _classify_material_comic_props(mat_name: str, has_emission: bool, metallic: float) -> tuple[str, float, float, float]:
    """
    Return (bump_style, ink_weight, hatch_weight, sss_weight) for each material.
    SSS is bright on dragon wings, silk ribbons, kimono, skin/ears, throat, flames, and orbs!
    """
    ml = mat_name.lower()
    if any(k in ml for k in ("eye", "pupil")):
        return ("smooth", 0.35, 0.05, 0.25)
    if any(k in ml for k in ("wing",)):
        return ("vein", 0.72, 0.30, 0.96)
    if any(k in ml for k in ("hagoromo", "silk")):
        return ("silk", 0.68, 0.25, 0.92)
    if any(k in ml for k in ("throat", "sinew", "skin", "porcelain")):
        return ("organic", 0.78, 0.32, 0.85)
    if any(k in ml for k in ("orb", "halo", "flare", "flame", "hellfire", "soul", "violet")):
        return ("energy", 0.30, 0.08, 0.88)
    if any(k in ml for k in ("scale", "belly", "chitin")):
        return ("scales", 0.92, 0.65, 0.22)
    if any(k in ml for k in ("obsidian", "magma", "volcanic")):
        return ("volcanic", 0.95, 0.82, 0.12 if not has_emission else 0.45)
    if any(k in ml for k in ("gold", "mandala", "steel", "iron", "claw", "blade")):
        return ("metal", 0.88, 0.42, 0.04)
    if any(k in ml for k in ("lacquer",)):
        return ("lacquer", 0.92, 0.58, 0.08)
    if any(k in ml for k in ("kimono", "robe", "obi", "kesa", "cloth", "crimson", "parch", "shimenawa")):
        return ("fabric", 0.84, 0.62, 0.58)
    if any(k in ml for k in ("mane", "hair", "smoke", "tendril")):
        return ("strands", 0.85, 0.72, 0.35)
    if any(k in ml for k in ("wood", "drum", "mask", "horn", "fang", "ivory", "tusk", "bone")):
        return ("carved", 0.90, 0.55, 0.28)
    if metallic > 0.5:
        return ("metal", 0.86, 0.40, 0.04)
    return ("fabric", 0.82, 0.52, 0.40)


def enhance_materials_for_baking(meshes: list[bpy.types.Object], asset_scale: float = 1.0) -> dict[str, dict]:
    """
    Upgrade every material on the asset with rich 3D procedural ukiyo-e micro-detail bump
    (for razor-sharp 4K Cycles tangent-space normal baking!) and record comic-mask properties.
    Preserves all original TEX_IMAGE textures (sampled via UVSource) and Emission channels!
    """
    mat_meta: dict[str, dict] = {}
    visited = set()
    tex_scale = max(1.0, 1.0 / max(asset_scale, 0.1))

    for m in meshes:
        for sl in m.material_slots:
            mat = sl.material
            if not mat or mat.name in visited or not mat.node_tree:
                continue
            visited.add(mat.name)
            nt = mat.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if not bsdf:
                continue

            em_str_sock = bsdf.inputs.get("Emission Strength")
            em_col_sock = bsdf.inputs.get("Emission Color")
            has_em = False
            if em_str_sock and (em_str_sock.is_linked or em_str_sock.default_value > 0.05):
                if em_col_sock and (em_col_sock.is_linked or max(em_col_sock.default_value[:3]) > 0.05):
                    has_em = True
            met_val = bsdf.inputs["Metallic"].default_value if not bsdf.inputs["Metallic"].is_linked else 0.5

            bump_style, ink_w, hatch_w, sss_w = _classify_material_comic_props(mat.name, has_em, met_val)
            mat_meta[mat.name] = {
                "bump_style": bump_style,
                "ink": ink_w,
                "hatch": hatch_w,
                "sss": sss_w,
                "has_emission": has_em,
            }

            if bump_style == "smooth":
                continue

            # Add 3D Object-space procedural micro-detail bump stacked onto BSDF Normal
            tc = nt.nodes.new("ShaderNodeTexCoord")
            tc.location = (-900, -420)

            bump = nt.nodes.new("ShaderNodeBump")
            bump.location = (-260, -420)
            bump.inputs["Distance"].default_value = 0.035 * asset_scale

            if bump_style == "scales":
                vor = nt.nodes.new("ShaderNodeTexVoronoi")
                vor.feature = "F1"
                vor.inputs["Scale"].default_value = 26.0 * tex_scale
                vor.location = (-680, -380)
                nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])

                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.inputs["Scale"].default_value = 60.0 * tex_scale
                noi.inputs["Detail"].default_value = 6.0
                noi.inputs["Roughness"].default_value = 0.65
                noi.location = (-680, -580)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])

                mix = nt.nodes.new("ShaderNodeMath")
                mix.operation = "MULTIPLY_ADD"
                mix.inputs[1].default_value = 0.72
                mix.location = (-460, -420)
                nt.links.new(vor.outputs["Distance"], mix.inputs[0])
                nt.links.new(noi.outputs["Fac"], mix.inputs[2])
                bump.inputs["Strength"].default_value = 0.82
                nt.links.new(mix.outputs["Value"], bump.inputs["Height"])

            elif bump_style == "volcanic":
                vor = nt.nodes.new("ShaderNodeTexVoronoi")
                vor.feature = "DISTANCE_TO_EDGE"
                vor.inputs["Scale"].default_value = 14.0 * tex_scale
                vor.location = (-680, -380)
                nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])

                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.noise_type = "RIDGED_MULTIFRACTAL"
                noi.inputs["Scale"].default_value = 26.0 * tex_scale
                noi.inputs["Detail"].default_value = 7.0
                noi.location = (-680, -580)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])

                mix = nt.nodes.new("ShaderNodeMath")
                mix.operation = "MULTIPLY_ADD"
                mix.inputs[1].default_value = 0.65
                mix.location = (-460, -420)
                nt.links.new(vor.outputs["Distance"], mix.inputs[0])
                nt.links.new(noi.outputs["Fac"], mix.inputs[2])
                bump.inputs["Strength"].default_value = 0.88
                nt.links.new(mix.outputs["Value"], bump.inputs["Height"])

            elif bump_style in ("metal", "lacquer"):
                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.inputs["Scale"].default_value = 46.0 * tex_scale
                noi.inputs["Detail"].default_value = 5.0
                noi.inputs["Roughness"].default_value = 0.55
                noi.location = (-660, -420)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.42 if bump_style == "lacquer" else 0.50
                nt.links.new(noi.outputs["Fac"], bump.inputs["Height"])

            elif bump_style in ("fabric", "silk"):
                wav = nt.nodes.new("ShaderNodeTexWave")
                wav.wave_type = "BANDS"
                wav.bands_direction = "DIAGONAL"
                wav.inputs["Scale"].default_value = 40.0 * tex_scale
                wav.inputs["Distortion"].default_value = 2.8
                wav.inputs["Detail"].default_value = 4.0
                wav.location = (-660, -420)
                nt.links.new(tc.outputs["Object"], wav.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.56 if bump_style == "fabric" else 0.42
                nt.links.new(wav.outputs["Fac"], bump.inputs["Height"])

            elif bump_style == "vein":
                wav = nt.nodes.new("ShaderNodeTexWave")
                wav.wave_type = "BANDS"
                wav.inputs["Scale"].default_value = 18.0 * tex_scale
                wav.inputs["Distortion"].default_value = 6.5
                wav.inputs["Detail"].default_value = 5.0
                wav.location = (-660, -420)
                nt.links.new(tc.outputs["Object"], wav.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.72
                nt.links.new(wav.outputs["Fac"], bump.inputs["Height"])

            else:  # organic, strands, carved, energy
                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.inputs["Scale"].default_value = 32.0 * tex_scale
                noi.inputs["Detail"].default_value = 6.0
                noi.inputs["Roughness"].default_value = 0.62
                noi.location = (-660, -420)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.64 if bump_style != "energy" else 0.36
                nt.links.new(noi.outputs["Fac"], bump.inputs["Height"])

            # Chain over any existing Normal link on BSDF
            norm_in = bsdf.inputs.get("Normal")
            if norm_in is not None:
                if norm_in.is_linked:
                    orig_src = norm_in.links[0].from_socket
                    nt.links.remove(norm_in.links[0])
                    nt.links.new(orig_src, bump.inputs["Normal"])
                nt.links.new(bump.outputs["Normal"], norm_in)

    return mat_meta


def _image_to_numpy(img: bpy.types.Image) -> np.ndarray:
    w, h = img.size[0], img.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    return buf.reshape((h, w, 4))


def _save_numpy_png(arr: np.ndarray, out_path: Path, rgba: bool = True) -> None:
    """
    Save exact float32 [0, 1] array (H, W, 3 or 4) directly to 8-bit PNG via Blender
    with ZERO AgX/Filmic tone-mapping or unwanted gamma shifts.
    """
    h, w = arr.shape[0], arr.shape[1]
    if arr.shape[2] == 3:
        out = np.ones((h, w, 4), dtype=np.float32)
        out[:, :, :3] = np.clip(arr, 0.0, 1.0)
    else:
        out = np.clip(arr, 0.0, 1.0).astype(np.float32)

    img = bpy.data.images.new(name="__save_tmp", width=w, height=h, alpha=rgba, float_buffer=False, is_data=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = str(out_path)
    img.file_format = "PNG"
    scene = bpy.context.scene
    prev_fmt = scene.render.image_settings.file_format
    prev_cm = scene.render.image_settings.color_mode
    prev_cd = scene.render.image_settings.color_depth
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if rgba else "RGB"
    scene.render.image_settings.color_depth = "8"
    img.save()
    scene.render.image_settings.file_format = prev_fmt
    scene.render.image_settings.color_mode = prev_cm
    scene.render.image_settings.color_depth = prev_cd
    bpy.data.images.remove(img)


def _linear_to_srgb(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(np.maximum(x, 1e-8), 1.0 / 2.4) - 0.055)


def _make_bake_proxy(meshes: list[bpy.types.Object], name: str = "__AAA_BakeProxy") -> bpy.types.Object:
    """Create a temporary Rest-Pose joined copy of meshes for unified Cycles 4K baking."""
    copies = []
    for m in meshes:
        cp = m.copy()
        cp.data = m.data.copy()
        bpy.context.collection.objects.link(cp)
        # Apply world transform and remove Armature modifier so it sits in clean Rest Pose
        for md in list(cp.modifiers):
            cp.modifiers.remove(md)
        cp.parent = None
        cp.matrix_world = m.matrix_world.copy()
        # Ensure UVMap is active for baking while UVSource remains for source sampling
        if "UVMap" in cp.data.uv_layers:
            cp.data.uv_layers.active = cp.data.uv_layers["UVMap"]
            cp.data.uv_layers["UVMap"].active = True
        copies.append(cp)

    set_active_and_select(copies, active=copies[0])
    if len(copies) > 1:
        bpy.ops.object.join()
    proxy = bpy.context.view_layer.objects.active
    proxy.name = name
    # Ensure UVMap is active on joined proxy
    if "UVMap" in proxy.data.uv_layers:
        proxy.data.uv_layers.active = proxy.data.uv_layers["UVMap"]
        proxy.data.uv_layers["UVMap"].active = True
    return proxy


def _set_bake_target_image(mats: list[bpy.types.Material], img: bpy.types.Image) -> None:
    """Ensure every material on the bake proxy has an active unselected-safe TEX_IMAGE pointing to img."""
    for mat in mats:
        if not mat or not mat.node_tree:
            continue
        nt = mat.node_tree
        for n in nt.nodes:
            n.select = False
        bnode = nt.nodes.get("__AAA_BAKE_TARGET")
        if bnode is None:
            bnode = nt.nodes.new("ShaderNodeTexImage")
            bnode.name = "__AAA_BAKE_TARGET"
            bnode.location = (650, 380)
        bnode.image = img
        bnode.select = True
        nt.nodes.active = bnode


def _wire_proxy_emit_mode(mats: list[bpy.types.Material], mat_meta: dict[str, dict], mode: str, ao_dist: float = 0.45) -> None:
    """
    Temporarily connect Material Output Surface on proxy materials to an Emission shader
    carrying the exact requested bake channel (zero lighting tint, noise-free!).
    mode in {'bsdf', 'albedo', 'rm_curv', 'mask_ihs', 'emission', 'ao_contact'}.
    """
    for mat in mats:
        if not mat or not mat.node_tree:
            continue
        nt = mat.node_tree
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not out or not bsdf:
            continue

        # Clean previous helper nodes
        for n in list(nt.nodes):
            if n.name.startswith("__BK_"):
                nt.nodes.remove(n)

        surf_in = out.inputs["Surface"]
        for lk in list(surf_in.links):
            nt.links.remove(lk)

        if mode == "bsdf":
            nt.links.new(bsdf.outputs["BSDF"], surf_in)
            continue

        em = nt.nodes.new("ShaderNodeEmission")
        em.name = "__BK_Emit"
        em.inputs["Strength"].default_value = 1.0
        nt.links.new(em.outputs["Emission"], surf_in)

        if mode == "ao_contact":
            # Bounded-distance dual-sided contact AO heals any inverted/thin source shells automatically!
            ao_out = nt.nodes.new("ShaderNodeAmbientOcclusion")
            ao_out.name = "__BK_AO_Out"
            ao_out.samples = 16
            ao_out.inside = False
            ao_out.only_local = False
            ao_out.inputs["Distance"].default_value = ao_dist

            ao_in = nt.nodes.new("ShaderNodeAmbientOcclusion")
            ao_in.name = "__BK_AO_In"
            ao_in.samples = 8
            ao_in.inside = True
            ao_in.only_local = False
            ao_in.inputs["Distance"].default_value = ao_dist

            mx = nt.nodes.new("ShaderNodeMath")
            mx.name = "__BK_AO_Max"
            mx.operation = "MAXIMUM"
            nt.links.new(ao_out.outputs["AO"], mx.inputs[0])
            nt.links.new(ao_in.outputs["AO"], mx.inputs[1])

            comb = nt.nodes.new("ShaderNodeCombineColor")
            comb.name = "__BK_AO_Comb"
            nt.links.new(mx.outputs["Value"], comb.inputs["Red"])
            nt.links.new(mx.outputs["Value"], comb.inputs["Green"])
            nt.links.new(mx.outputs["Value"], comb.inputs["Blue"])
            nt.links.new(comb.outputs["Color"], em.inputs["Color"])

        elif mode == "albedo":
            bc = bsdf.inputs["Base Color"]
            if bc.is_linked:
                nt.links.new(bc.links[0].from_socket, em.inputs["Color"])
            else:
                em.inputs["Color"].default_value = tuple(bc.default_value)

        elif mode == "rm_curv":
            # R = Geometry.Pointiness (contrasted around 0.5), G = Roughness, B = Metallic
            comb = nt.nodes.new("ShaderNodeCombineColor")
            comb.name = "__BK_Comb"
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            geo.name = "__BK_Geo"
            # Contrast Pointiness (0.42..0.58 -> 0..1) so ridges=bright, crevices=dark!
            mr = nt.nodes.new("ShaderNodeMapRange")
            mr.name = "__BK_MR"
            mr.clamp = True
            mr.inputs["From Min"].default_value = 0.43
            mr.inputs["From Max"].default_value = 0.57
            mr.inputs["To Min"].default_value = 0.0
            mr.inputs["To Max"].default_value = 1.0
            nt.links.new(geo.outputs["Pointiness"], mr.inputs["Value"])
            nt.links.new(mr.outputs["Result"], comb.inputs["Red"])

            r_in = bsdf.inputs["Roughness"]
            if r_in.is_linked:
                nt.links.new(r_in.links[0].from_socket, comb.inputs["Green"])
            else:
                comb.inputs["Green"].default_value = float(r_in.default_value)

            m_in = bsdf.inputs["Metallic"]
            if m_in.is_linked:
                nt.links.new(m_in.links[0].from_socket, comb.inputs["Blue"])
            else:
                comb.inputs["Blue"].default_value = float(m_in.default_value)

            nt.links.new(comb.outputs["Color"], em.inputs["Color"])

        elif mode == "mask_ihs":
            # R = Ink Weight, G = Hatch Weight, B = SSS Weight
            meta = mat_meta.get(mat.name, {"ink": 0.82, "hatch": 0.50, "sss": 0.35})
            em.inputs["Color"].default_value = (meta["ink"], meta["hatch"], meta["sss"], 1.0)

        elif mode == "emission":
            em_col = bsdf.inputs.get("Emission Color")
            em_str = bsdf.inputs.get("Emission Strength")
            strength_val = float(em_str.default_value) if (em_str and not em_str.is_linked) else 1.0
            if em_str and not em_str.is_linked and strength_val <= 1e-4:
                em.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
            elif em_col is not None:
                # Scale emission nicely into [0, 1] HDR-compressed range (strength / 2.2) so bright cores glow vividly
                scale_f = min(1.0, strength_val / 2.2) if not (em_str and em_str.is_linked) else 1.0
                if em_col.is_linked:
                    hsv_mul = nt.nodes.new("ShaderNodeVectorMath")
                    hsv_mul.name = "__BK_EmMul"
                    hsv_mul.operation = "SCALE"
                    hsv_mul.inputs["Scale"].default_value = scale_f
                    nt.links.new(em_col.links[0].from_socket, hsv_mul.inputs[0])
                    nt.links.new(hsv_mul.outputs["Vector"], em.inputs["Color"])
                else:
                    c = em_col.default_value
                    em.inputs["Color"].default_value = (
                        min(1.0, c[0] * scale_f),
                        min(1.0, c[1] * scale_f),
                        min(1.0, c[2] * scale_f),
                        1.0,
                    )
            else:
                em.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)


def bake_4k_textures(
    asset_name: str,
    meshes: list[bpy.types.Object],
    mat_meta: dict[str, dict],
    resolution: int = 4096,
    ao_samples: int = 24,
    is_team_colored: bool = False,
    ao_bake_groups: list[list[str]] | None = None,
) -> Path:
    """
    Bake genuine 4096x4096 AAA PBR + Ukiyo-e Comic texture maps on RTX 4060 Cycles OptiX:
      - albedo.png      (4096x4096 RGBA sRGB; A=1.0 for heroes/demons exempt from team tint)
      - normal.png      (4096x4096 RGB Linear OpenGL +X +Y +Z tangent-space)
      - orm.png         (4096x4096 RGB Linear: R=AO, G=Roughness, B=Metallic)
      - comic_mask.png  (4096x4096 RGBA Linear: R=Curvature/Cavity, G=Ink, B=Hatch, A=SSS)
      - emission.png    (4096x4096 RGB sRGB)
    """
    t0 = time.perf_counter()
    scene = bpy.context.scene
    out_dir = OUT_TEX_ROOT / asset_name
    out_dir.mkdir(parents=True, exist_ok=True)

    # Hide real meshes from Cycles rays during bake so only the BakeProxy renders
    orig_hide_render = {o.name: o.hide_render for o in bpy.data.objects}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = True

    proxy = _make_bake_proxy(meshes, "__AAA_BakeProxy")
    proxy.hide_render = False

    # Clone proxy materials so we don't mutate original material node trees destructively
    proxy_mats = []
    for idx, sl in enumerate(proxy.material_slots):
        if sl.material:
            cm = sl.material.copy()
            proxy.material_slots[idx].material = cm
            proxy_mats.append(cm)
            if sl.material.name in mat_meta:
                mat_meta[cm.name] = mat_meta[sl.material.name]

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
        margin: int = 12,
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

    # 1. Albedo (1-sample EMIT, noise-free!)
    print(f"[Bake 4K] {asset_name}: 1/6 Albedo...")
    _wire_proxy_emit_mode(proxy_mats, mat_meta, "albedo")
    albedo_lin = run_bake("EMIT", samples=1)[:, :, :3]

    # 2. Roughness + Metallic + Geometric Pointiness Curvature (1-sample EMIT)
    print(f"[Bake 4K] {asset_name}: 2/6 Curvature/Roughness/Metallic...")
    _wire_proxy_emit_mode(proxy_mats, mat_meta, "rm_curv")
    rm_curv = run_bake("EMIT", samples=1)[:, :, :3]
    pointiness = rm_curv[:, :, 0]
    roughness = np.clip(rm_curv[:, :, 1], 0.04, 0.98)
    metallic = np.clip(rm_curv[:, :, 2], 0.0, 1.0)

    # 3. Comic Mask Weights (Ink, Hatch, SSS) (1-sample EMIT)
    print(f"[Bake 4K] {asset_name}: 3/6 Comic Mask (Ink/Hatch/SSS)...")
    _wire_proxy_emit_mode(proxy_mats, mat_meta, "mask_ihs")
    ihs = run_bake("EMIT", samples=1)[:, :, :3]
    ink_w = ihs[:, :, 0]
    hatch_w = ihs[:, :, 1]
    sss_w = ihs[:, :, 2]

    # 4. Emission (1-sample EMIT)
    print(f"[Bake 4K] {asset_name}: 4/6 Emission...")
    _wire_proxy_emit_mode(proxy_mats, mat_meta, "emission")
    emission_lin = run_bake("EMIT", samples=1)[:, :, :3]

    # 5. Tangent-Space OpenGL +Y Normal Map (1-sample NORMAL on restored BSDF with procedural micro-bump!)
    print(f"[Bake 4K] {asset_name}: 5/6 Tangent Normal (+X +Y +Z OpenGL)...")
    _wire_proxy_emit_mode(proxy_mats, mat_meta, "bsdf")
    normal_rgb = run_bake("NORMAL", samples=1)[:, :, :3]
    # Enforce exact unit length + clean neutral fallback on unused background texels
    nx = normal_rgb[:, :, 0] * 2.0 - 1.0
    ny = normal_rgb[:, :, 1] * 2.0 - 1.0
    nz = np.maximum(normal_rgb[:, :, 2] * 2.0 - 1.0, 0.05)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    normal_clean = np.stack(((nx / nlen) * 0.5 + 0.5, (ny / nlen) * 0.5 + 0.5, (nz / nlen) * 0.5 + 0.5), axis=-1)

    # 6. Bounded-Distance Dual-Sided Contact Ambient Occlusion on RTX 4060 OptiX!
    #    (ShaderNodeAmbientOcclusion shoots 16+8 rays per sample x 4 samples = 96 AO rays/texel!)
    bb_pts = [proxy.matrix_world @ Vector(c) for c in proxy.bound_box]
    proxy_diag = max((Vector((max(p.x for p in bb_pts), max(p.y for p in bb_pts), max(p.z for p in bb_pts))) - Vector((min(p.x for p in bb_pts), min(p.y for p in bb_pts), min(p.z for p in bb_pts)))).length, 1.0)
    ao_dist = proxy_diag * 0.14
    print(f"[Bake 4K] {asset_name}: 6/6 Contact Ambient Occlusion (dist={ao_dist:.2f}m, OptiX)...", flush=True)
    if ao_bake_groups:
        # Bake mutually exclusive morph groups (e.g. Jorogumo MaidenSkirt vs SpiderParts) separately so they don't shadow each other!
        proxy.hide_render = True
        ao_accum = np.ones((resolution, resolution), dtype=np.float32)
        for gi, group_names in enumerate(ao_bake_groups):
            grp_objs = [m for m in meshes if m.name in group_names]
            if not grp_objs:
                continue
            gp = _make_bake_proxy(grp_objs, f"__AAA_AOProxy_{gi}")
            gp.hide_render = False
            gp_mats = []
            for idx, sl in enumerate(gp.material_slots):
                if sl.material:
                    cm = sl.material.copy()
                    gp.material_slots[idx].material = cm
                    gp_mats.append(cm)
            _set_bake_target_image(gp_mats, bake_img)
            _wire_proxy_emit_mode(gp_mats, mat_meta, "ao_contact", ao_dist=ao_dist)
            ao_rgba = run_bake("EMIT", samples=4, clear=True, obj=gp, margin=12)
            mask = ao_rgba[:, :, 3] > 0.5
            ao_accum = np.where(mask, ao_rgba[:, :, 0], ao_accum)
            gp_data = gp.data
            bpy.data.objects.remove(gp, do_unlink=True)
            bpy.data.meshes.remove(gp_data)
            for cm in gp_mats:
                if cm.users == 0:
                    bpy.data.materials.remove(cm)
        ao_raw = np.clip(ao_accum, 0.0, 1.0)
    else:
        _wire_proxy_emit_mode(proxy_mats, mat_meta, "ao_contact", ao_dist=ao_dist)
        ao_rgba = run_bake("EMIT", samples=4)
        ao_raw = np.where(ao_rgba[:, :, 3] > 0.5, ao_rgba[:, :, 0], 1.0)
    # Crisp ukiyo-e contact AO range [0.22..1.0] (punchy crevice shadows without muddy black limbs)
    ao = np.clip(0.22 + 0.78 * np.clip(ao_raw, 0.0, 1.0), 0.22, 1.0)

    # --- High-Resolution NumPy Ukiyo-e / Comic Compositing ---
    # Derive crisp micro-curvature from 4K tangent normal divergence so fine bumps also register in ComicMask!
    dnx = np.roll(nx, -1, axis=1) - np.roll(nx, 1, axis=1)
    dny = np.roll(ny, 1, axis=0) - np.roll(ny, -1, axis=0)
    micro_curv = np.clip(0.5 - 0.35 * (dnx + dny), 0.0, 1.0)

    # Combined Curvature/Cavity channel (0 = deep crevice, 0.5 = flat, 1 = sharp edge highlight)
    cavity = np.clip(0.55 * pointiness + 0.25 * micro_curv + 0.20 * ao, 0.0, 1.0)

    # Boost Ink Weight in tight cavities & dark crevices for crisp sumi-e linework
    crevice_boost = np.clip((0.55 - ao) * 1.4, 0.0, 0.35) + np.clip((0.46 - cavity) * 1.1, 0.0, 0.25)
    ink_final = np.clip(ink_w + crevice_boost, 0.0, 1.0)

    # Hatching / Ben-Day shadow mask (stronger in shadowed areas, zero on glowing emissions)
    em_lum = 0.299 * emission_lin[:, :, 0] + 0.587 * emission_lin[:, :, 1] + 0.114 * emission_lin[:, :, 2]
    em_suppress = np.clip(1.0 - em_lum * 2.5, 0.0, 1.0)
    hatch_final = np.clip(hatch_w * (0.45 + 0.55 * (1.0 - ao * 0.65)) * em_suppress, 0.0, 1.0)

    # Subtle ukiyo-e pigment vibrancy & crevice contact depth on Albedo
    albedo_srgb = _linear_to_srgb(albedo_lin)
    lum = (0.299 * albedo_srgb[:, :, 0] + 0.587 * albedo_srgb[:, :, 1] + 0.114 * albedo_srgb[:, :, 2])[:, :, None]
    # Gentle 12% saturation pop for vibrant AAA ukiyo-e colors + subtle ridge crispness
    albedo_srgb = np.clip(lum + (albedo_srgb - lum) * 1.12, 0.0, 1.0)
    albedo_srgb = np.clip(albedo_srgb * (0.88 + 0.22 * cavity[:, :, None]), 0.0, 1.0)

    albedo_rgba = np.ones((resolution, resolution, 4), dtype=np.float32)
    albedo_rgba[:, :, :3] = albedo_srgb
    # Heroes & Demons are exempt from team-color wash (alpha = 1.0 = no clan recolor mask)
    albedo_rgba[:, :, 3] = 0.0 if is_team_colored else 1.0

    orm_rgb = np.stack((ao, roughness, metallic), axis=-1)
    comic_rgba = np.stack((cavity, ink_final, hatch_final, np.clip(sss_w, 0.0, 1.0)), axis=-1)
    emission_srgb = _linear_to_srgb(emission_lin)

    # Save all 5 crisp 4096x4096 PNGs!
    _save_numpy_png(albedo_rgba, out_dir / "albedo.png", rgba=True)
    _save_numpy_png(normal_clean, out_dir / "normal.png", rgba=False)
    _save_numpy_png(orm_rgb, out_dir / "orm.png", rgba=False)
    _save_numpy_png(comic_rgba, out_dir / "comic_mask.png", rgba=True)
    _save_numpy_png(emission_srgb, out_dir / "emission.png", rgba=False)

    # Cleanup bake proxy, temp materials, and bake buffer
    proxy_data = proxy.data
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.meshes.remove(proxy_data)
    for cm in proxy_mats:
        if cm.users == 0:
            bpy.data.materials.remove(cm)
    bpy.data.images.remove(bake_img)

    # Restore render visibility
    for o in bpy.data.objects:
        if o.name in orig_hide_render:
            o.hide_render = orig_hide_render[o.name]

    print(
        f"[Bake 4K] {asset_name} complete in {time.perf_counter()-t0:.1f}s -> {out_dir} "
        f"(AO_mean={ao.mean():.3f}, Cav_mean={cavity.mean():.3f}, Em_max={emission_srgb.max():.3f})"
    )
    return out_dir


# ---------------------------------------------------------------------------
# 8. Unified Material Assignment (512px WEBP fallback) + 4-Tier LOD Generator
# ---------------------------------------------------------------------------
def build_aaa_export_material(asset_name: str, tex_dir: Path, preview_size: int = 512) -> bpy.types.Material:
    """
    Create ONE clean unified PBR export material with 512px embedded fallback preview textures
    (so .glb stays lean & fast while Godot's aaa_comic_post_import.gd binds full 4K maps!).
    """
    mat = bpy.data.materials.new(name=f"Mat_{asset_name}_AAA")
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def load_preview(fname: str, colorspace: str) -> bpy.types.Image:
        img = bpy.data.images.load(str(tex_dir / fname), check_existing=False)
        img.name = f"{asset_name}_{fname[:-4]}_512"
        img.scale(preview_size, preview_size)
        img.colorspace_settings.name = colorspace
        img.pack()
        return img

    # Albedo
    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.location = (-340, 260)
    tex_alb.image = load_preview("albedo.png", "sRGB")
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    # ORM (R=AO, G=Roughness, B=Metallic)
    tex_orm = nt.nodes.new("ShaderNodeTexImage")
    tex_orm.location = (-420, -20)
    tex_orm.image = load_preview("orm.png", "Non-Color")
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.location = (-120, -20)
    nt.links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # Normal (OpenGL +Y)
    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.location = (-420, -300)
    tex_nrm.image = load_preview("normal.png", "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.location = (-120, -300)
    nt.links.new(tex_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    # Emission
    tex_em = nt.nodes.new("ShaderNodeTexImage")
    tex_em.location = (-340, -560)
    tex_em.image = load_preview("emission.png", "sRGB")
    nt.links.new(tex_em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.6

    return mat


def finalize_meshes_and_generate_lods(
    meshes: list[bpy.types.Object],
    export_mat: bpy.types.Material,
    lod_ratios: tuple[float, float, float] = (0.42, 0.15, 0.035),
    min_lod3_tris: int = 180,
) -> dict[str, list[bpy.types.Object]]:
    """
    Strip UVSource (leaving only clean unified UVMap), assign export_mat, rename base meshes
    to <BaseName>_LOD0, and generate clean _LOD1 (~42%), _LOD2 (~15%), _LOD3 (~3.5%) copies
    with preserved Vertex Groups, UVs, and Armature binding!
    """
    t0 = time.perf_counter()
    lod_groups: dict[str, list[bpy.types.Object]] = {}

    for m in meshes:
        base_name = m.name
        # Remove UVSource so final GLB only exports clean non-overlapping UVMap (TEXCOORD_0)
        uvs = m.data.uv_layers
        if "UVSource" in uvs and "UVMap" in uvs:
            uvs.remove(uvs["UVSource"])
        if "UVMap" in uvs:
            uvs["UVMap"].active = True
            uvs["UVMap"].active_render = True

        # Assign unified export material
        m.data.materials.clear()
        m.data.materials.append(export_mat)
        for p in m.data.polygons:
            p.material_index = 0
            p.use_smooth = True

        # Rename LOD0 preserving gameplay prefix!
        m.data.validate(verbose=False)
        m.name = f"{base_name}_LOD0"
        m.data.name = f"{base_name}_LOD0"
        lod_list = [m]
        lod0_tris = get_mesh_tri_count(m)

        # Generate LOD1, LOD2, LOD3
        for li, ratio in enumerate(lod_ratios, start=1):
            dup = m.copy()
            dup.data = m.data.copy()
            dup.name = f"{base_name}_LOD{li}"
            dup.data.name = f"{base_name}_LOD{li}"
            bpy.context.collection.objects.link(dup)

            set_active_and_select([dup], active=dup)
            arm_mod = next((md for md in dup.modifiers if md.type == "ARMATURE"), None)
            arm_target = arm_mod.object if arm_mod else None
            if arm_mod:
                dup.modifiers.remove(arm_mod)

            floor_tris = min_lod3_tris if li == 3 else (min_lod3_tris * 2 if li == 2 else min_lod3_tris * 4)
            eff_ratio = max(ratio, min(0.95, floor_tris / max(1, lod0_tris)))

            dec = dup.modifiers.new(name=f"LOD{li}_Decimate", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = eff_ratio
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)
            dup.data.validate(verbose=False)
            dup.data.polygons.foreach_set("use_smooth", [True] * len(dup.data.polygons))

            if arm_target:
                new_arm = dup.modifiers.new(name="Armature", type="ARMATURE")
                new_arm.object = arm_target

            lod_list.append(dup)

        lod_groups[base_name] = lod_list

    totals = [sum(get_mesh_tri_count(lod_groups[b][i]) for b in lod_groups) for i in range(4)]
    print(
        f"[LODs] Generated 4 tiers in {time.perf_counter()-t0:.1f}s | "
        f"LOD0={totals[0]:,} LOD1={totals[1]:,} LOD2={totals[2]:,} LOD3={totals[3]:,}"
    )
    return lod_groups


# ---------------------------------------------------------------------------
# 9. Clean Purge & glTF 2.0 (.glb) Export
# ---------------------------------------------------------------------------
def export_aaa_glb(arm: bpy.types.Object | None, out_glb: Path) -> None:
    """Purge stale source data blocks, verify NLA clips, and export lean AAA .glb."""
    out_glb.parent.mkdir(parents=True, exist_ok=True)

    # Remove unused materials & images (keeps .glb lean with only 512px WEBP previews!)
    for mat in list(bpy.data.materials):
        if mat.users == 0:
            bpy.data.materials.remove(mat)
    for img in list(bpy.data.images):
        if img.users == 0:
            bpy.data.images.remove(img)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)

    # Ensure Armature is in Rest Pose with action=None and all NLA tracks active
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

    tmp_glb = out_glb.with_name(f".{out_glb.stem}.tmp.glb")
    if tmp_glb.exists():
        try:
            tmp_glb.unlink()
        except OSError:
            pass

    bpy.ops.export_scene.gltf(
        filepath=str(tmp_glb),
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="WEBP",
        export_image_quality=75,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_skins=True,
        export_def_bones=False,
        export_rest_position_armature=True,
    )
    # Atomic replace with retry for Windows OneDrive transient file locks
    for attempt in range(15):
        try:
            os.replace(tmp_glb, out_glb)
            break
        except PermissionError:
            if attempt == 14:
                raise
            time.sleep(0.5)
    sz_mb = out_glb.stat().st_size / (1024 * 1024)
    print(f"[Export GLB] Saved {out_glb} ({sz_mb:.2f} MB)", flush=True)
