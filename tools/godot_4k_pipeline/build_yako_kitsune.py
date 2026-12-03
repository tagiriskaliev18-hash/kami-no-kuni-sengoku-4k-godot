"""
Build bespoke Blender 5.3 sculpted Evil Mythological Japanese Fox Yokai — Яко / Ногицунэ (yokai_kitsune)
and export lean GLB with Cycles-baked 2K PBR textures + 5 NLA animations (Idle, Walk, Run, Attack, Death).

Usage:
  blender --factory-startup --background --python godot_remaster/tools/godot_4k_pipeline/build_yako_kitsune.py
"""

from __future__ import annotations

import math
import os
import time
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

ROOT = Path(__file__).resolve().parents[3]
OUT_GLB = ROOT / "godot_remaster" / "assets" / "raw_glb" / "nature_props" / "yokai_kitsune.glb"
TEX_DIR = ROOT / "godot_remaster" / "assets" / "textures_4k" / "yako_kitsune"

FPS = 30
BAKE_RES = 2048
EXPORT_TEX_RES = 1024


def setup_cycles_optix(scene: bpy.types.Scene) -> str:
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
    scene.render.bake.margin = 16
    scene.render.bake.margin_type = "EXTEND"
    scene.render.bake.target = "IMAGE_TEXTURES"
    print(f"[Yako] Cycles backend: {chosen}", flush=True)
    return chosen


def make_proc_mat(
    name: str,
    col_a: tuple[float, float, float],
    col_b: tuple[float, float, float],
    roughness: float,
    metallic: float,
    noise_scale: float = 18.0,
    bump_strength: float = 0.16,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    y_grad: tuple[float, float] | None = None,
    voronoi: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-880, 120)

    if voronoi:
        tex = nt.nodes.new("ShaderNodeTexVoronoi")
        tex.feature = "F1"
        tex.inputs["Scale"].default_value = noise_scale
        tex.location = (-620, 220)
        nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
        fac = tex.outputs["Distance"]
    else:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = noise_scale
        tex.inputs["Detail"].default_value = 7.0
        tex.inputs["Roughness"].default_value = 0.65
        tex.location = (-620, 220)
        nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
        fac = tex.outputs["Fac"]

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.location = (-280, 220)
    mix.inputs["A"].default_value = (*col_a, 1.0)
    mix.inputs["B"].default_value = (*col_b, 1.0)

    if y_grad is not None:
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        sep.location = (-620, -40)
        nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.clamp = True
        mr.inputs["From Min"].default_value = y_grad[0]
        mr.inputs["From Max"].default_value = y_grad[1]
        mr.location = (-450, -40)
        nt.links.new(sep.outputs["Y"], mr.inputs["Value"])
        comb = nt.nodes.new("ShaderNodeMath")
        comb.operation = "MULTIPLY_ADD"
        comb.inputs[1].default_value = 0.40
        comb.location = (-360, 80)
        nt.links.new(fac, comb.inputs[0])
        nt.links.new(mr.outputs["Result"], comb.inputs[2])
        nt.links.new(comb.outputs["Value"], mix.inputs["Factor"])
    else:
        nt.links.new(fac, mix.inputs["Factor"])

    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    if bump_strength > 0.001:
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = 0.016
        bump.location = (-180, -140)
        nt.links.new(fac, bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    mat["export_roughness"] = float(roughness)
    mat["export_metallic"] = float(metallic)
    mat["export_emission"] = list(emission) if emission else [0.0, 0.0, 0.0]
    mat["export_emission_strength"] = float(emission_strength)
    return mat


class MeshBuilder:
    def __init__(self, obj: bpy.types.Object):
        self.obj = obj
        self.bm = bmesh.new()
        self.deform = self.bm.verts.layers.deform.verify()

    def _vg(self, bone_name: str) -> int:
        vg = self.obj.vertex_groups.get(bone_name)
        if vg is None:
            vg = self.obj.vertex_groups.new(name=bone_name)
        return vg.index

    def _mat(self, mat_name: str) -> int:
        for i, sl in enumerate(self.obj.material_slots):
            if sl.material and sl.material.name == mat_name:
                return i
        mat = bpy.data.materials[mat_name]
        self.obj.data.materials.append(mat)
        return len(self.obj.material_slots) - 1

    def _weight_vert(self, v: bmesh.types.BMVert, weights: dict[str, float]) -> None:
        tot = sum(w for w in weights.values() if w > 0.0)
        if tot <= 1e-6:
            return
        dv = v[self.deform]
        for bn, w in weights.items():
            if w > 0.0:
                dv[self._vg(bn)] = w / tot

    def add_tube(
        self,
        points: list[Vector],
        radii: list[float],
        mat_name: str,
        weights: dict[str, float] | list[dict[str, float]],
        sides: int = 12,
        flatten_x: float = 1.0,
        flatten_z: float = 1.0,
        cap_start: bool = True,
        cap_end: bool = True,
        ridge_amp: float = 0.0,
        ridge_count: int = 0,
        twist: float = 0.0,
        up_hint: Vector = Vector((0.0, 0.0, 1.0)),
    ) -> None:
        n_pts = len(points)
        if n_pts < 2:
            return
        mi = self._mat(mat_name)
        w_list = [weights] * n_pts if isinstance(weights, dict) else weights
        rings: list[list[bmesh.types.BMVert]] = []
        prev_n: Vector | None = None

        for i, pt in enumerate(points):
            if i == 0:
                tang = (points[1] - points[0]).normalized()
            elif i == n_pts - 1:
                tang = (points[-1] - points[-2]).normalized()
            else:
                tang = (points[i + 1] - points[i - 1]).normalized()
            if tang.length < 1e-6:
                tang = Vector((0.0, -1.0, 0.0))

            if prev_n is None:
                ref = up_hint if abs(tang.dot(up_hint)) < 0.92 else Vector((1.0, 0.0, 0.0))
                nvec = tang.cross(ref).normalized()
            else:
                nvec = prev_n - tang * prev_n.dot(tang)
                if nvec.length < 1e-5:
                    ref = Vector((1.0, 0.0, 0.0)) if abs(tang.x) < 0.9 else Vector((0.0, 0.0, 1.0))
                    nvec = tang.cross(ref).normalized()
                else:
                    nvec.normalize()
            bvec = tang.cross(nvec).normalized()
            prev_n = nvec

            r_base = radii[i]
            t_norm = i / max(1, n_pts - 1)
            ring: list[bmesh.types.BMVert] = []
            for s in range(sides):
                ang = math.tau * s / sides + twist * t_norm
                r = r_base
                if ridge_count > 0 and ridge_amp != 0.0:
                    r += ridge_amp * r_base * math.sin(ridge_count * ang)
                off = nvec * (math.cos(ang) * r * flatten_x) + bvec * (math.sin(ang) * r * flatten_z)
                v = self.bm.verts.new(pt + off)
                self._weight_vert(v, w_list[i])
                ring.append(v)
            rings.append(ring)

        for i in range(n_pts - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s]))
                f.material_index = mi
                f.smooth = True

        if cap_start and radii[0] > 1e-5:
            vc = self.bm.verts.new(points[0])
            self._weight_vert(vc, w_list[0])
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((vc, rings[0][s2], rings[0][s]))
                f.material_index = mi
                f.smooth = True

        if cap_end and radii[-1] > 1e-5:
            vc = self.bm.verts.new(points[-1])
            self._weight_vert(vc, w_list[-1])
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((vc, rings[-1][s], rings[-1][s2]))
                f.material_index = mi
                f.smooth = True

    def add_sphere(
        self,
        center: Vector,
        radius: Vector | float,
        mat_name: str,
        weights: dict[str, float],
        segs: int = 14,
        rings: int = 10,
        rot_euler: Euler | None = None,
    ) -> None:
        mi = self._mat(mat_name)
        rx, ry, rz = (radius, radius, radius) if isinstance(radius, (int, float)) else (radius.x, radius.y, radius.z)
        rmat = rot_euler.to_matrix() if rot_euler else Matrix.Identity(3)

        v_bot = self.bm.verts.new(center + rmat @ Vector((0.0, 0.0, -rz)))
        v_top = self.bm.verts.new(center + rmat @ Vector((0.0, 0.0, rz)))
        self._weight_vert(v_bot, weights)
        self._weight_vert(v_top, weights)

        lat_rings: list[list[bmesh.types.BMVert]] = []
        for ri in range(1, rings):
            phi = math.pi * (-0.5 + ri / rings)
            cp, sp = math.cos(phi), math.sin(phi)
            ring: list[bmesh.types.BMVert] = []
            for si in range(segs):
                th = math.tau * si / segs
                lp = Vector((math.cos(th) * cp * rx, math.sin(th) * cp * ry, sp * rz))
                vt = self.bm.verts.new(center + rmat @ lp)
                self._weight_vert(vt, weights)
                ring.append(vt)
            lat_rings.append(ring)

        for si in range(segs):
            si2 = (si + 1) % segs
            f = self.bm.faces.new((v_bot, lat_rings[0][si2], lat_rings[0][si]))
            f.material_index = mi
            f.smooth = True
        for ri in range(len(lat_rings) - 1):
            r0, r1 = lat_rings[ri], lat_rings[ri + 1]
            for si in range(segs):
                si2 = (si + 1) % segs
                f = self.bm.faces.new((r0[si], r0[si2], r1[si2], r1[si]))
                f.material_index = mi
                f.smooth = True
        rt = lat_rings[-1]
        for si in range(segs):
            si2 = (si + 1) % segs
            f = self.bm.faces.new((v_top, rt[si], rt[si2]))
            f.material_index = mi
            f.smooth = True

    def add_torus(
        self,
        center: Vector,
        axis: Vector,
        major_r: float,
        minor_r: float,
        mat_name: str,
        weights: dict[str, float],
        major_segs: int = 20,
        minor_segs: int = 8,
    ) -> None:
        mi = self._mat(mat_name)
        ax = axis.normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(ax.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        u = ax.cross(ref).normalized()
        v = ax.cross(u).normalized()

        grid: list[list[bmesh.types.BMVert]] = []
        for i in range(major_segs):
            a = math.tau * i / major_segs
            rad_dir = u * math.cos(a) + v * math.sin(a)
            ring_ctr = center + rad_dir * major_r
            ring: list[bmesh.types.BMVert] = []
            for j in range(minor_segs):
                b = math.tau * j / minor_segs
                pt = ring_ctr + rad_dir * (math.cos(b) * minor_r) + ax * (math.sin(b) * minor_r)
                vert = self.bm.verts.new(pt)
                self._weight_vert(vert, weights)
                ring.append(vert)
            grid.append(ring)

        for i in range(major_segs):
            i2 = (i + 1) % major_segs
            for j in range(minor_segs):
                j2 = (j + 1) % minor_segs
                f = self.bm.faces.new((grid[i][j], grid[i2][j], grid[i2][j2], grid[i][j2]))
                f.material_index = mi
                f.smooth = True

    def add_blade(
        self,
        pts: list[Vector],
        widths: list[float],
        thickness: float,
        mat_name: str,
        weights: list[dict[str, float]] | dict[str, float],
        normal_dir: Vector = Vector((0.0, 0.0, 1.0)),
    ) -> None:
        """Jagged spectral fur/flame blade or tattered shide ribbon."""
        mi = self._mat(mat_name)
        n = len(pts)
        w_list = [weights] * n if isinstance(weights, dict) else weights
        rings: list[list[bmesh.types.BMVert]] = []
        for i, p in enumerate(pts):
            tang = (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
            side = tang.cross(normal_dir)
            if side.length < 1e-5:
                side = tang.cross(Vector((1.0, 0.0, 0.0)))
            side.normalize()
            up_v = side.cross(tang).normalized()
            w = widths[i]
            th = thickness * (1.0 - 0.72 * (i / max(1, n - 1)))
            ring = [
                self.bm.verts.new(p + side * w),
                self.bm.verts.new(p + up_v * th),
                self.bm.verts.new(p - side * w),
                self.bm.verts.new(p - up_v * th),
            ]
            for v in ring:
                self._weight_vert(v, w_list[i])
            rings.append(ring)

        for i in range(n - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(4):
                s2 = (s + 1) % 4
                f = self.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s]))
                f.material_index = mi
                f.smooth = True

        f0 = self.bm.faces.new(list(reversed(rings[0])))
        f0.material_index = mi
        f1 = self.bm.faces.new(rings[-1])
        f1.material_index = mi

    def commit(self) -> None:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(self.obj.data)
        self.bm.free()
        self.obj.data.polygons.foreach_set("use_smooth", [True] * len(self.obj.data.polygons))
        self.obj.data.validate(verbose=False)
        self.obj.data.update()


# ---------------------------------------------------------------------------
# Materials for Evil Yako / Nogitsune
# ---------------------------------------------------------------------------
def build_materials() -> list[bpy.types.Material]:
    return [
        make_proc_mat("Mat_Yako_ObsidianFur", (0.04, 0.035, 0.055), (0.11, 0.08, 0.14), roughness=0.72, metallic=0.04, noise_scale=28.0, bump_strength=0.22),
        make_proc_mat("Mat_Yako_CrimsonBelly", (0.28, 0.02, 0.04), (0.58, 0.06, 0.10), roughness=0.68, metallic=0.02, noise_scale=22.0, bump_strength=0.16),
        make_proc_mat("Mat_Yako_BoneSpike", (0.68, 0.62, 0.52), (0.88, 0.82, 0.70), roughness=0.38, metallic=0.04, noise_scale=20.0, bump_strength=0.14),
        make_proc_mat("Mat_Yako_EarCrimsonTip", (0.12, 0.03, 0.06), (0.78, 0.06, 0.18), roughness=0.58, metallic=0.02, noise_scale=20.0, bump_strength=0.14, y_grad=(0.55, 0.85)),
        make_proc_mat("Mat_Yako_IvoryFang", (0.86, 0.82, 0.72), (0.98, 0.96, 0.90), roughness=0.26, metallic=0.02, noise_scale=24.0, bump_strength=0.06),
        make_proc_mat("Mat_Yako_EvilEyeGlow", (0.95, 0.04, 0.35), (0.78, 0.10, 0.92), roughness=0.10, metallic=0.0, noise_scale=12.0, bump_strength=0.02, emission=(0.98, 0.08, 0.48), emission_strength=4.8),
        make_proc_mat("Mat_Yako_TarnishedIron", (0.10, 0.09, 0.12), (0.22, 0.18, 0.24), roughness=0.44, metallic=0.84, noise_scale=26.0, bump_strength=0.18, voronoi=True),
        make_proc_mat("Mat_Yako_BloodShimenawa", (0.42, 0.02, 0.03), (0.74, 0.05, 0.06), roughness=0.78, metallic=0.0, noise_scale=30.0, bump_strength=0.24),
        make_proc_mat("Mat_Yako_SpectralTail", (0.45, 0.03, 0.18), (0.86, 0.08, 0.56), roughness=0.35, metallic=0.05, noise_scale=16.0, bump_strength=0.14, emission=(0.82, 0.08, 0.50), emission_strength=2.5, y_grad=(0.35, 1.35)),
    ]


# ---------------------------------------------------------------------------
# Skeleton3D (Root, Hip, Spine, Neck, Head, Jaw, Ears, 4 Limbs, 7 Tail Chains)
# ---------------------------------------------------------------------------
# Crouched predatory posture facing -Y (Godot +Z), grounded at Z = 0.0
P_HIP = Vector((0.0, 0.32, 0.64))
P_SPINE1 = Vector((0.0, 0.06, 0.68))
P_SPINE2 = Vector((0.0, -0.22, 0.76))
P_NECK = Vector((0.0, -0.44, 0.88))
P_HEAD = Vector((0.0, -0.62, 1.02))
P_SNOUT = Vector((0.0, -0.96, 0.94))
P_JAW_HINGE = Vector((0.0, -0.68, 0.94))
P_JAW_TIP = Vector((0.0, -0.94, 0.87))

TAIL_COUNT = 7
TAIL_BASES: list[tuple[Vector, Vector, Vector, Vector]] = []
for ti in range(TAIL_COUNT):
    # Fan -54 deg to +54 deg symmetrically across 7 tails!
    fan_frac = (ti - 3) / 3.0  # -1..+1
    yaw = fan_frac * math.radians(56.0)
    pitch_lift = math.radians(46.0 - abs(fan_frac) * 14.0)
    dir_a = Vector((math.sin(yaw) * math.cos(pitch_lift), math.cos(yaw) * math.cos(pitch_lift), math.sin(pitch_lift))).normalized()
    # Slight upward/outward demonic flare on B and C segments
    dir_b = (dir_a + Vector((math.sin(yaw) * 0.25, 0.12, 0.42))).normalized()
    dir_c = (dir_b + Vector((math.sin(yaw) * 0.30, -0.10, 0.35))).normalized()
    t0 = Vector((fan_frac * 0.08, 0.42 - abs(fan_frac) * 0.05, 0.68 - abs(fan_frac) * 0.04))
    t1 = t0 + dir_a * 0.42
    t2 = t1 + dir_b * 0.44
    t3 = t2 + dir_c * 0.42
    TAIL_BASES.append((t0, t1, t2, t3))


def build_armature() -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("Yako_Armature")
    arm = bpy.data.objects.new("Yako_Armature", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name: str, head: Vector, tail: Vector, parent_name: str | None = None) -> bpy.types.EditBone:
        b = eb.new(name)
        b.head = tuple(head)
        b.tail = tuple(tail)
        b.use_deform = True
        if parent_name:
            b.parent = eb[parent_name]
        return b

    add_bone("Root", Vector((0.0, 0.0, 0.0)), Vector((0.0, 0.0, 0.35)))
    add_bone("Hip", P_HIP, P_SPINE1, "Root")
    add_bone("Spine1", P_SPINE1, P_SPINE2, "Hip")
    add_bone("Spine2", P_SPINE2, P_NECK, "Spine1")
    add_bone("Neck", P_NECK, P_HEAD, "Spine2")
    add_bone("Head", P_HEAD, P_SNOUT, "Neck")
    add_bone("Jaw", P_JAW_HINGE, P_JAW_TIP, "Head")

    for sx, side_ch in ((-1.0, "L"), (1.0, "R")):
        # Ears
        ear_base = P_HEAD + Vector((sx * 0.11, 0.04, 0.10))
        ear_tip = P_HEAD + Vector((sx * 0.22, 0.16, 0.38))
        add_bone(f"Ear_{side_ch}", ear_base, ear_tip, "Head")

        # Front limbs (Shoulder -> UpperArm -> Forearm -> Paw_F)
        sh = Vector((sx * 0.15, -0.26, 0.72))
        el = Vector((sx * 0.20, -0.18, 0.44))
        wr = Vector((sx * 0.18, -0.34, 0.12))
        pf = Vector((sx * 0.18, -0.48, 0.04))
        add_bone(f"Shoulder_{side_ch}", Vector((sx * 0.08, -0.24, 0.76)), sh, "Spine2")
        add_bone(f"UpperArm_{side_ch}", sh, el, f"Shoulder_{side_ch}")
        add_bone(f"Forearm_{side_ch}", el, wr, f"UpperArm_{side_ch}")
        add_bone(f"Paw_F{side_ch}", wr, pf, f"Forearm_{side_ch}")

        # Hind limbs (Thigh -> Shin -> Paw_R)
        hp = Vector((sx * 0.15, 0.30, 0.60))
        kn = Vector((sx * 0.19, 0.16, 0.36))
        hk = Vector((sx * 0.18, 0.38, 0.16))
        pr = Vector((sx * 0.18, 0.26, 0.04))
        add_bone(f"Thigh_{side_ch}", hp, kn, "Hip")
        add_bone(f"Shin_{side_ch}", kn, hk, f"Thigh_{side_ch}")
        add_bone(f"Paw_R{side_ch}", hk, pr, f"Shin_{side_ch}")

    # 7 Spectral Tail Chains (Tail0..Tail6 x A/B/C)
    for ti, (t0, t1, t2, t3) in enumerate(TAIL_BASES):
        add_bone(f"Tail{ti}_A", t0, t1, "Hip")
        add_bone(f"Tail{ti}_B", t1, t2, f"Tail{ti}_A")
        add_bone(f"Tail{ti}_C", t2, t3, f"Tail{ti}_B")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


# ---------------------------------------------------------------------------
# Sculpt Evil Yako Mesh
# ---------------------------------------------------------------------------
def build_yako_mesh(arm: bpy.types.Object, mats: list[bpy.types.Material]) -> bpy.types.Object:
    me = bpy.data.meshes.new("Yako_Kitsune_Mesh")
    obj = bpy.data.objects.new("Yako_Kitsune_Mesh", me)
    bpy.context.collection.objects.link(obj)
    obj.parent = arm
    amod = obj.modifiers.new("Armature", "ARMATURE")
    amod.object = arm
    for m in mats:
        me.materials.append(m)

    mb = MeshBuilder(obj)

    # 1. SLEEK CROUCHED PREDATORY TORSO & SPINE
    torso_pts = [
        P_HIP + Vector((0.0, 0.10, -0.02)),
        P_HIP,
        P_SPINE1,
        P_SPINE2,
        P_NECK,
        P_HEAD + Vector((0.0, 0.08, -0.04)),
    ]
    torso_rads = [0.11, 0.16, 0.135, 0.205, 0.165, 0.13]
    torso_ws = [
        {"Hip": 1.0},
        {"Hip": 0.9, "Spine1": 0.1},
        {"Spine1": 0.85, "Hip": 0.15},
        {"Spine2": 0.9, "Spine1": 0.1},
        {"Neck": 0.85, "Spine2": 0.15},
        {"Head": 0.6, "Neck": 0.4},
    ]
    mb.add_tube(torso_pts, torso_rads, "Mat_Yako_ObsidianFur", torso_ws, sides=16, flatten_x=0.86, flatten_z=1.14, ridge_amp=0.05, ridge_count=6)

    # Dark Crimson Underbelly (chest keel through ribcage to pelvis)
    belly_pts = [
        P_HIP + Vector((0.0, 0.04, -0.08)),
        P_SPINE1 + Vector((0.0, 0.0, -0.09)),
        P_SPINE2 + Vector((0.0, 0.0, -0.14)),
        P_NECK + Vector((0.0, 0.0, -0.10)),
    ]
    belly_rads = [0.09, 0.095, 0.135, 0.095]
    belly_ws = [{"Hip": 1.0}, {"Spine1": 1.0}, {"Spine2": 1.0}, {"Neck": 1.0}]
    mb.add_tube(belly_pts, belly_rads, "Mat_Yako_CrimsonBelly", belly_ws, sides=12, flatten_x=0.85, flatten_z=0.75)

    # Jagged Obsidian Dorsal Fur Hackles along Spine
    for hi in range(6):
        t = hi / 5.0
        hp = (P_HIP if t < 0.35 else P_SPINE1 if t < 0.7 else P_SPINE2).lerp(P_NECK, t) + Vector((0.0, 0.0, 0.15 + 0.04 * math.sin(t * math.pi)))
        bw = {"Hip": 1.0} if t < 0.3 else ({"Spine1": 1.0} if t < 0.6 else {"Spine2": 1.0})
        mb.add_blade([hp, hp + Vector((0.0, 0.12, 0.14)), hp + Vector((0.0, 0.24, 0.18))], [0.04, 0.055, 0.008], 0.024, "Mat_Yako_ObsidianFur", bw, normal_dir=Vector((1.0, 0.0, 0.0)))

    # 2. JAGGED BONE-LIKE SHOULDER SPIKES + SPINE SPURS
    for sx, side_ch in ((-1.0, "L"), (1.0, "R")):
        w_sh = {f"Shoulder_{side_ch}": 0.65, "Spine2": 0.35}
        sh_ctr = Vector((sx * 0.17, -0.22, 0.78))
        # 3 dramatic asymmetric curved bone spikes erupting from each shoulder blade
        spike_specs = [
            (Vector((0.0, -0.02, 0.02)), Vector((sx * 0.16, 0.10, 0.26)), 0.042),
            (Vector((0.0, 0.06, 0.00)), Vector((sx * 0.20, 0.20, 0.16)), 0.034),
            (Vector((0.0, -0.08, -0.02)), Vector((sx * 0.14, 0.02, 0.14)), 0.028),
        ]
        for off0, off1, r0 in spike_specs:
            p0 = sh_ctr + off0
            p2 = sh_ctr + off1
            p1 = p0.lerp(p2, 0.52) + Vector((sx * 0.02, -0.03, 0.04))
            mb.add_tube([p0, p1, p2], [r0, r0 * 0.55, 0.005], "Mat_Yako_BoneSpike", w_sh, sides=8, ridge_amp=0.10, ridge_count=5)

    # 3. WICKED SNARLING FOX-DEMON SKULL, JAGGED EARS, IVORY FANGS, GLOWING CRIMSON-VIOLET EYES
    w_head = {"Head": 1.0}
    w_jaw = {"Jaw": 1.0}
    # Narrow Angular Demon Cranium
    mb.add_sphere(P_HEAD + Vector((0.0, 0.02, 0.01)), Vector((0.145, 0.165, 0.13)), "Mat_Yako_ObsidianFur", w_head, segs=16, rings=10)
    # Sharp Gaunt Cheekbones & Brow Ridges
    for sx in (-1.0, 1.0):
        mb.add_tube(
            [P_HEAD + Vector((sx * 0.11, 0.06, 0.05)), P_HEAD + Vector((sx * 0.12, -0.10, 0.06)), P_HEAD + Vector((sx * 0.05, -0.20, 0.02))],
            [0.038, 0.034, 0.022],
            "Mat_Yako_BoneSpike",
            w_head,
            sides=8,
        )
        # Jagged Cheek Fur Ruff Tufts
        mb.add_blade(
            [P_HEAD + Vector((sx * 0.12, 0.04, -0.02)), P_HEAD + Vector((sx * 0.22, 0.12, -0.04)), P_HEAD + Vector((sx * 0.28, 0.20, -0.01))],
            [0.04, 0.05, 0.006],
            0.018,
            "Mat_Yako_ObsidianFur",
            w_head,
            normal_dir=Vector((0.0, 0.0, 1.0)),
        )

    # Elongated Snarling Upper Snout
    snout_pts = [
        P_HEAD + Vector((0.0, -0.08, -0.01)),
        P_HEAD + Vector((0.0, -0.22, -0.03)),
        P_SNOUT + Vector((0.0, 0.04, -0.01)),
        P_SNOUT,
    ]
    mb.add_tube(snout_pts, [0.115, 0.075, 0.048, 0.032], "Mat_Yako_ObsidianFur", w_head, sides=12, flatten_x=0.82, flatten_z=0.72)
    # Curled Snarl Nose Tip
    mb.add_sphere(P_SNOUT + Vector((0.0, -0.01, 0.005)), Vector((0.026, 0.024, 0.020)), "Mat_Yako_TarnishedIron", w_head, segs=10, rings=6)

    # Glowing Crimson-Violet Demon Eyes (slanted fierce almond eyes!)
    for sx in (-1.0, 1.0):
        ep = P_HEAD + Vector((sx * 0.085, -0.11, 0.038))
        mb.add_sphere(ep, Vector((0.022, 0.038, 0.018)), "Mat_Yako_EvilEyeGlow", w_head, segs=12, rings=8, rot_euler=Euler((0.25, -sx * 0.35, -sx * 0.42)))

    # Hinged Snarling Lower Jaw (ajar by default so fangs gleam!)
    jaw_pts = [
        P_JAW_HINGE + Vector((0.0, 0.04, 0.0)),
        P_JAW_HINGE.lerp(P_JAW_TIP, 0.55) + Vector((0.0, 0.0, -0.02)),
        P_JAW_TIP + Vector((0.0, 0.0, -0.025)),
    ]
    mb.add_tube(jaw_pts, [0.072, 0.045, 0.024], "Mat_Yako_ObsidianFur", w_jaw, sides=10, flatten_x=0.85, flatten_z=0.55)

    # Bared Ivory Fangs (Upper & Lower Canines + Serrated Incisors!)
    for sx in (-1.0, 1.0):
        # Upper canine fang
        uf = P_HEAD + Vector((sx * 0.042, -0.28, -0.048))
        mb.add_tube([uf, uf + Vector((0.0, -0.008, -0.032)), uf + Vector((0.0, -0.004, -0.064))], [0.013, 0.008, 0.002], "Mat_Yako_IvoryFang", w_head, sides=7, up_hint=Vector((0.0, -1.0, 0.0)))
        # Upper side teeth
        for dy_t in (-0.18, -0.22):
            tp = P_HEAD + Vector((sx * 0.046, dy_t, -0.042))
            mb.add_tube([tp, tp + Vector((0.0, 0.0, -0.032))], [0.009, 0.002], "Mat_Yako_IvoryFang", w_head, sides=5, up_hint=Vector((0.0, -1.0, 0.0)))
        # Lower canine fang
        lf = P_JAW_TIP + Vector((sx * 0.028, 0.045, -0.010))
        mb.add_tube([lf, lf + Vector((0.0, -0.005, 0.026)), lf + Vector((0.0, 0.0, 0.050))], [0.011, 0.007, 0.002], "Mat_Yako_IvoryFang", w_jaw, sides=7, up_hint=Vector((0.0, -1.0, 0.0)))
    # Tiny front incisors
    for ix in (-0.014, 0.0, 0.014):
        ip = P_SNOUT + Vector((ix, 0.025, -0.022))
        mb.add_tube([ip, ip + Vector((0.0, 0.0, -0.022))], [0.006, 0.0015], "Mat_Yako_IvoryFang", w_head, sides=5, up_hint=Vector((0.0, -1.0, 0.0)))

    # Jagged Pointed Ears with Crimson Tips (Ear_L, Ear_R)
    for sx, side_ch in ((-1.0, "L"), (1.0, "R")):
        w_ear = {f"Ear_{side_ch}": 0.85, "Head": 0.15}
        e0 = P_HEAD + Vector((sx * 0.10, 0.04, 0.09))
        e1 = P_HEAD + Vector((sx * 0.16, 0.09, 0.24))
        e2 = P_HEAD + Vector((sx * 0.22, 0.16, 0.39))
        mb.add_blade([e0, e1, e2], [0.075, 0.052, 0.006], 0.028, "Mat_Yako_EarCrimsonTip", w_ear, normal_dir=Vector((-sx * 0.35, -0.9, 0.2)).normalized())
        # Jagged ear notch spurs
        mb.add_blade([e1 + Vector((sx * 0.02, 0.02, 0.0)), e1 + Vector((sx * 0.09, 0.07, 0.04))], [0.025, 0.004], 0.012, "Mat_Yako_EarCrimsonTip", w_ear, normal_dir=Vector((0.0, -1.0, 0.0)))

    # 4. CURSED NECK COLLAR: TATTERED BLOOD-RED SHIMENAWA ROPE + DARK TARNISHED IRON BELL/AMULET
    neck_c = P_NECK.lerp(P_HEAD, 0.35)
    mb.add_torus(neck_c, (P_HEAD - P_NECK).normalized(), 0.165, 0.036, "Mat_Yako_BloodShimenawa", {"Neck": 0.75, "Spine2": 0.25}, major_segs=22, minor_segs=8)
    mb.add_torus(neck_c + Vector((0.0, 0.03, -0.02)), (P_HEAD - P_NECK).normalized(), 0.175, 0.028, "Mat_Yako_BloodShimenawa", {"Neck": 0.75, "Spine2": 0.25}, major_segs=22, minor_segs=8)
    # Tattered hanging rope ends & torn shide strips
    for sx in (-1.0, 1.0):
        rp0 = neck_c + Vector((sx * 0.13, -0.08, -0.08))
        mb.add_blade([rp0, rp0 + Vector((sx * 0.05, 0.04, -0.16)), rp0 + Vector((sx * 0.09, 0.10, -0.28))], [0.026, 0.032, 0.005], 0.010, "Mat_Yako_BloodShimenawa", {"Neck": 0.6, "Spine2": 0.4}, normal_dir=Vector((0.0, -1.0, 0.0)))
    # Dark Tarnished Iron Cursed Bell / Amulet at throat
    bell_p = neck_c + Vector((0.0, -0.14, -0.17))
    mb.add_sphere(bell_p, 0.068, "Mat_Yako_TarnishedIron", {"Neck": 0.85, "Spine2": 0.15}, segs=14, rings=10)
    mb.add_torus(bell_p, Vector((0.0, -1.0, 0.1)).normalized(), 0.070, 0.012, "Mat_Yako_TarnishedIron", {"Neck": 0.85, "Spine2": 0.15}, major_segs=16, minor_segs=6)
    mb.add_sphere(bell_p + Vector((0.0, -0.02, -0.045)), Vector((0.038, 0.022, 0.016)), "Mat_Yako_EvilEyeGlow", {"Neck": 0.85, "Spine2": 0.15}, segs=10, rings=6)

    # 5. CROUCHED DIGITIGRADE LIMBS & OBSIDIAN CLAWS (Grounded at Z = 0.0!)
    for sx, side_ch in ((-1.0, "L"), (1.0, "R")):
        # Foreleg
        sh = Vector((sx * 0.15, -0.26, 0.72))
        el = Vector((sx * 0.20, -0.18, 0.44))
        wr = Vector((sx * 0.18, -0.34, 0.12))
        pf = Vector((sx * 0.18, -0.46, 0.042))
        mb.add_tube(
            [sh, el, wr, pf],
            [0.105, 0.072, 0.048, 0.058],
            "Mat_Yako_ObsidianFur",
            [{f"Shoulder_{side_ch}": 0.4, f"UpperArm_{side_ch}": 0.6}, {f"UpperArm_{side_ch}": 0.5, f"Forearm_{side_ch}": 0.5}, {f"Forearm_{side_ch}": 0.8, f"Paw_F{side_ch}": 0.2}, {f"Paw_F{side_ch}": 1.0}],
            sides=12,
        )
        # 4 razor claws per forepaw touching ground Z=0.0
        for ci in range(4):
            cx = (ci - 1.5) * 0.026
            cp0 = pf + Vector((cx, -0.03, -0.01))
            cp1 = pf + Vector((cx * 1.15, -0.11, -0.038))
            mb.add_tube([cp0, cp1], [0.013, 0.002], "Mat_Yako_BoneSpike", {f"Paw_F{side_ch}": 1.0}, sides=6, up_hint=Vector((0.0, 0.0, 1.0)))

        # Hindleg
        hp = Vector((sx * 0.15, 0.30, 0.60))
        kn = Vector((sx * 0.19, 0.16, 0.36))
        hk = Vector((sx * 0.18, 0.38, 0.16))
        pr = Vector((sx * 0.18, 0.26, 0.042))
        mb.add_tube(
            [hp, kn, hk, pr],
            [0.115, 0.082, 0.050, 0.056],
            "Mat_Yako_ObsidianFur",
            [{f"Thigh_{side_ch}": 1.0}, {f"Thigh_{side_ch}": 0.5, f"Shin_{side_ch}": 0.5}, {f"Shin_{side_ch}": 0.8, f"Paw_R{side_ch}": 0.2}, {f"Paw_R{side_ch}": 1.0}],
            sides=12,
        )
        for ci in range(4):
            cx = (ci - 1.5) * 0.025
            cp0 = pr + Vector((cx, -0.03, -0.01))
            cp1 = pr + Vector((cx * 1.15, -0.10, -0.038))
            mb.add_tube([cp0, cp1], [0.012, 0.002], "Mat_Yako_BoneSpike", {f"Paw_R{side_ch}": 1.0}, sides=6, up_hint=Vector((0.0, 0.0, 1.0)))

    # 6. 7 JAGGED, FLARING CRIMSON-VIOLET SPECTRAL TAILS (Tail0..Tail6)
    for ti, (t0, t1, t2, t3) in enumerate(TAIL_BASES):
        ba, bb, bc = f"Tail{ti}_A", f"Tail{ti}_B", f"Tail{ti}_C"
        # Core jagged flaring tail plume
        t_pts = [t0, t0.lerp(t1, 0.55), t1, t1.lerp(t2, 0.55), t2, t2.lerp(t3, 0.60), t3 + (t3 - t2).normalized() * 0.14]
        t_rads = [0.055, 0.095, 0.125, 0.145, 0.110, 0.062, 0.008]
        t_ws = [
            {ba: 1.0},
            {ba: 0.85, bb: 0.15},
            {ba: 0.45, bb: 0.55},
            {bb: 0.85, bc: 0.15},
            {bb: 0.35, bc: 0.65},
            {bc: 1.0},
            {bc: 1.0},
        ]
        mb.add_tube(t_pts, t_rads, "Mat_Yako_SpectralTail", t_ws, sides=10, flatten_x=0.82, ridge_amp=0.26, ridge_count=5, twist=1.8)

        # Jagged flaring spectral flame-blades sprouting off each tail!
        t_dir = (t3 - t1).normalized()
        side_v = t_dir.cross(Vector((0.0, 0.0, 1.0)))
        if side_v.length < 1e-4:
            side_v = Vector((1.0, 0.0, 0.0))
        side_v.normalize()
        for sgn in (-1.0, 1.0):
            # Lower barb blade
            b0 = t1 + side_v * (sgn * 0.05)
            b1 = t1.lerp(t2, 0.65) + side_v * (sgn * 0.18) + Vector((0.0, 0.0, 0.08))
            b2 = t2 + side_v * (sgn * 0.24) + Vector((0.0, -0.04, 0.16))
            mb.add_blade([b0, b1, b2], [0.045, 0.068, 0.007], 0.016, "Mat_Yako_SpectralTail", [{ba: 0.5, bb: 0.5}, {bb: 1.0}, {bb: 0.4, bc: 0.6}], normal_dir=Vector((0.0, 0.0, 1.0)))
            # Upper tip flare blade
            u0 = t2 + side_v * (sgn * 0.04)
            u1 = t2.lerp(t3, 0.6) + side_v * (sgn * 0.14) + Vector((0.0, 0.02, 0.10))
            u2 = t3 + side_v * (sgn * 0.11) + (t3 - t2).normalized() * 0.18
            mb.add_blade([u0, u1, u2], [0.036, 0.052, 0.005], 0.012, "Mat_Yako_SpectralTail", [{bb: 0.3, bc: 0.7}, {bc: 1.0}, {bc: 1.0}], normal_dir=Vector((0.0, 0.0, 1.0)))

    mb.commit()
    return obj


# ---------------------------------------------------------------------------
# UV Unwrap + Cycles Bake + Embedded WEBP Material Wiring
# ---------------------------------------------------------------------------
def unwrap_and_bake(mesh_obj: bpy.types.Object) -> dict[str, Path]:
    t0 = time.perf_counter()
    if "UVMap" in mesh_obj.data.uv_layers:
        mesh_obj.data.uv_layers.remove(mesh_obj.data.uv_layers["UVMap"])
    uv = mesh_obj.data.uv_layers.new(name="UVMap")
    uv.active = True
    uv.active_render = True

    bpy.context.scene.tool_settings.use_uv_select_sync = True
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(68.0),
        island_margin=0.004,
        area_weight=0.2,
        correct_aspect=True,
        scale_to_bounds=True,
    )
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Bake Proxy
    proxy = mesh_obj.copy()
    proxy.data = mesh_obj.data.copy()
    proxy.name = "__Yako_BakeProxy"
    bpy.context.collection.objects.link(proxy)
    for md in list(proxy.modifiers):
        proxy.modifiers.remove(md)

    proxy_mats = []
    for idx, sl in enumerate(proxy.material_slots):
        cm = sl.material.copy()
        cm["export_emission_strength"] = sl.material.get("export_emission_strength", 0.0)
        cm["export_emission"] = sl.material.get("export_emission", [0.0, 0.0, 0.0])
        proxy.material_slots[idx].material = cm
        proxy_mats.append(cm)

    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = (o != proxy)

    bake_img = bpy.data.images.new("__BakeBufYako", width=BAKE_RES, height=BAKE_RES, alpha=True, float_buffer=True, is_data=True)
    bake_img.colorspace_settings.name = "Non-Color"

    for cm in proxy_mats:
        nt = cm.node_tree
        img_node = nt.nodes.new("ShaderNodeTexImage")
        img_node.name = "__BakeNode"
        img_node.image = bake_img
        img_node.location = (420, 260)
        for n in nt.nodes:
            n.select = False
        img_node.select = True
        nt.nodes.active = img_node

    def run_bake(btype: str, samples: int) -> np.ndarray:
        bpy.context.scene.cycles.samples = samples
        bpy.ops.object.select_all(action="DESELECT")
        proxy.select_set(True)
        bpy.context.view_layer.objects.active = proxy
        kw = dict(type=btype, margin=16, margin_type="EXTEND", use_clear=True, uv_layer="UVMap")
        if btype == "NORMAL":
            kw.update(normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
        bpy.ops.object.bake(**kw)
        arr = np.empty(BAKE_RES * BAKE_RES * 4, dtype=np.float32)
        bake_img.pixels.foreach_get(arr)
        return arr.reshape((BAKE_RES, BAKE_RES, 4))

    print("[Yako] Baking 1/4 Normal...", flush=True)
    nrm_arr = run_bake("NORMAL", 1)[:, :, :3]
    nx = nrm_arr[:, :, 0] * 2.0 - 1.0
    ny = nrm_arr[:, :, 1] * 2.0 - 1.0
    nz = np.maximum(nrm_arr[:, :, 2] * 2.0 - 1.0, 0.05)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nrm_clean = np.stack(((nx / nlen) * 0.5 + 0.5, (ny / nlen) * 0.5 + 0.5, (nz / nlen) * 0.5 + 0.5), axis=-1)

    def set_emit_mode(mode: str) -> None:
        for cm in proxy_mats:
            nt = cm.node_tree
            out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
            bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
            em = next((n for n in nt.nodes if n.name == "__BakeEmit"), None)
            if em is None:
                em = nt.nodes.new("ShaderNodeEmission")
                em.name = "__BakeEmit"
                em.location = (220, 260)
            for lk in list(out.inputs["Surface"].links):
                nt.links.remove(lk)
            for lk in list(em.inputs["Color"].links):
                nt.links.remove(lk)

            if mode == "albedo":
                src = bsdf.inputs["Base Color"].links[0].from_socket if bsdf.inputs["Base Color"].is_linked else None
                if src:
                    nt.links.new(src, em.inputs["Color"])
                else:
                    em.inputs["Color"].default_value = bsdf.inputs["Base Color"].default_value
            elif mode == "emission":
                es = float(cm.get("export_emission_strength", 0.0))
                if es > 0.01:
                    ec = cm.get("export_emission", [0.9, 0.1, 0.5])
                    em.inputs["Color"].default_value = (ec[0], ec[1], ec[2], 1.0)
                else:
                    em.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
            elif mode == "ao":
                ao_n = next((n for n in nt.nodes if n.name == "__BakeAO"), None)
                if ao_n is None:
                    ao_n = nt.nodes.new("ShaderNodeAmbientOcclusion")
                    ao_n.name = "__BakeAO"
                    ao_n.samples = 12
                    ao_n.only_local = True
                    ao_n.inputs["Distance"].default_value = 0.36
                    ao_n.location = (-20, 260)
                nt.links.new(ao_n.outputs["AO"], em.inputs["Color"])
            nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    print("[Yako] Baking 2/4 Albedo...", flush=True)
    set_emit_mode("albedo")
    alb_lin = run_bake("EMIT", 1)[:, :, :3]

    print("[Yako] Baking 3/4 Emission...", flush=True)
    set_emit_mode("emission")
    em_lin = run_bake("EMIT", 1)[:, :, :3]

    print("[Yako] Baking 4/4 Contact AO...", flush=True)
    set_emit_mode("ao")
    ao_raw = np.clip(run_bake("EMIT", 4)[:, :, 0], 0.0, 1.0)
    ao = np.clip(0.30 + 0.70 * ao_raw, 0.30, 1.0)

    def lin_to_srgb(x: np.ndarray) -> np.ndarray:
        x = np.clip(x, 0.0, 1.0)
        return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0 / 2.4) - 0.055)

    alb_srgb = np.clip(lin_to_srgb(alb_lin) * (0.48 + 0.52 * ao[:, :, None]), 0.0, 1.0)
    em_srgb = lin_to_srgb(em_lin)

    TEX_DIR.mkdir(parents=True, exist_ok=True)

    def save_png(arr: np.ndarray, path: Path, is_srgb: bool) -> Path:
        h, w = arr.shape[:2]
        img = bpy.data.images.new(f"__save_{path.stem}", width=w, height=h, alpha=False, float_buffer=False)
        img.colorspace_settings.name = "sRGB" if is_srgb else "Non-Color"
        rgba = np.ones((h, w, 4), dtype=np.float32)
        rgba[:, :, :3] = arr
        img.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).ravel())
        img.filepath_raw = str(path)
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
        return path

    p_alb = save_png(alb_srgb, TEX_DIR / "albedo.png", True)
    p_nrm = save_png(nrm_clean, TEX_DIR / "normal.png", False)
    p_em = save_png(em_srgb, TEX_DIR / "emission.png", True)

    proxy_me = proxy.data
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.meshes.remove(proxy_me)
    for cm in proxy_mats:
        bpy.data.materials.remove(cm)
    bpy.data.images.remove(bake_img)
    mesh_obj.hide_render = False
    print(f"[Yako] Bake finished in {time.perf_counter() - t0:.1f}s", flush=True)
    return {"albedo": p_alb, "normal": p_nrm, "emission": p_em}


def wire_baked_textures(mats: list[bpy.types.Material], tex_paths: dict[str, Path]) -> None:
    def load_img(path: Path, cs: str, name: str) -> bpy.types.Image:
        img = bpy.data.images.load(str(path), check_existing=False)
        img.name = name
        if EXPORT_TEX_RES != BAKE_RES:
            img.scale(EXPORT_TEX_RES, EXPORT_TEX_RES)
        img.colorspace_settings.name = cs
        img.pack()
        return img

    img_alb = load_img(tex_paths["albedo"], "sRGB", "yokai_kitsune_albedo")
    img_nrm = load_img(tex_paths["normal"], "Non-Color", "yokai_kitsune_normal")
    img_em = load_img(tex_paths["emission"], "sRGB", "yokai_kitsune_emission")

    for mat in mats:
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        out.location = (420, 0)
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.location = (120, 0)
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

        t_alb = nt.nodes.new("ShaderNodeTexImage")
        t_alb.image = img_alb
        t_alb.location = (-260, 220)
        nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = img_nrm
        t_nrm.location = (-440, -120)
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-160, -120)
        nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

        bsdf.inputs["Roughness"].default_value = float(mat.get("export_roughness", 0.55))
        bsdf.inputs["Metallic"].default_value = float(mat.get("export_metallic", 0.0))

        es = float(mat.get("export_emission_strength", 0.0))
        if es > 0.01:
            t_em = nt.nodes.new("ShaderNodeTexImage")
            t_em.image = img_em
            t_em.location = (-260, -380)
            nt.links.new(t_em.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = es


# ---------------------------------------------------------------------------
# Animations (Idle, Walk, Run, Attack, Death)
# ---------------------------------------------------------------------------
def build_animations(arm: bpy.types.Object) -> None:
    bpy.context.scene.render.fps = FPS
    ad = arm.animation_data_create()

    def new_clip(name: str):
        act = bpy.data.actions.new(name=name)
        slot = act.slots.new(id_type="OBJECT", name=arm.name)
        ad.action = act
        ad.action_slot = slot
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)
        return act, slot

    def push_nla(name: str, act, slot) -> None:
        tr = ad.nla_tracks.new()
        tr.name = name
        st = tr.strips.new(name, 0, act)
        if hasattr(st, "action_slot"):
            st.action_slot = slot
        ad.action = None

    def world_rot_to_bone(bname: str, world_euler: Euler) -> Quaternion:
        bm = arm.data.bones[bname].matrix_local.to_3x3()
        return (bm.inverted() @ world_euler.to_matrix() @ bm).to_quaternion()

    def world_loc_to_bone(bname: str, world_delta: Vector) -> Vector:
        bm = arm.data.bones[bname].matrix_local.to_3x3()
        return bm.inverted() @ world_delta

    def key(bname: str, f: int, loc_w: Vector | None = None, rot_w: Euler | None = None) -> None:
        pb = arm.pose.bones[bname]
        if loc_w is not None:
            pb.location = world_loc_to_bone(bname, loc_w)
            pb.keyframe_insert(data_path="location", frame=f)
        if rot_w is not None:
            pb.rotation_quaternion = world_rot_to_bone(bname, rot_w)
            pb.keyframe_insert(data_path="rotation_quaternion", frame=f)

    # 1. Idle (2.0s = 60 frames): menacing prowl sway + serpentine 7-tail undulation + snarl breathe
    act, slot = new_clip("Idle")
    for si in range(13):
        t = si / 12.0
        f = int(round(t * 60))
        ph = t * math.tau
        key("Hip", f, loc_w=Vector((0.025 * math.sin(ph), 0.0, -0.025 + 0.02 * math.sin(ph * 2.0))), rot_w=Euler((0.04 * math.sin(ph * 2.0), 0.05 * math.sin(ph), 0.04 * math.cos(ph))))
        key("Spine2", f, rot_w=Euler((-0.05 * math.sin(ph * 2.0), -0.06 * math.sin(ph), 0.05 * math.sin(ph))))
        key("Head", f, rot_w=Euler((0.06 * math.sin(ph * 2.0), -0.08 * math.sin(ph), -0.10 * math.sin(ph))))
        key("Jaw", f, rot_w=Euler((-0.14 - 0.08 * math.sin(ph * 2.0), 0.0, 0.0)))
        for ti in range(TAIL_COUNT):
            tp = ph + ti * 0.72
            key(f"Tail{ti}_A", f, rot_w=Euler((0.14 * math.sin(tp), 0.0, 0.18 * math.cos(tp))))
            key(f"Tail{ti}_B", f, rot_w=Euler((0.20 * math.sin(tp - 0.7), 0.0, 0.24 * math.cos(tp - 0.7))))
            key(f"Tail{ti}_C", f, rot_w=Euler((0.24 * math.sin(tp - 1.4), 0.0, 0.28 * math.cos(tp - 1.4))))
    push_nla("Idle", act, slot)

    # 2. Walk (1.0s = 30 frames): sinister stalking quadruped prowl
    act, slot = new_clip("Walk")
    for si in range(11):
        t = si / 10.0
        f = int(round(t * 30))
        ph = t * math.tau
        key("Hip", f, loc_w=Vector((0.0, 0.0, -0.03 + 0.025 * abs(math.sin(ph * 2.0)))), rot_w=Euler((0.04 * math.sin(ph * 2.0), 0.06 * math.sin(ph), 0.05 * math.cos(ph))))
        key("Spine1", f, rot_w=Euler((0.04 * math.cos(ph * 2.0), 0.0, 0.08 * math.sin(ph))))
        key("Spine2", f, rot_w=Euler((-0.04 * math.cos(ph * 2.0), 0.0, -0.08 * math.sin(ph))))
        key("Head", f, rot_w=Euler((0.10, 0.0, -0.06 * math.sin(ph))))
        key("Jaw", f, rot_w=Euler((-0.12, 0.0, 0.0)))
        # Diagonal gait: FL+RR = sin(ph), FR+RL = -sin(ph)
        for side_ch, s_off in (("L", 0.0), ("R", math.pi)):
            fa = math.sin(ph + s_off)
            ra = math.sin(ph + s_off + math.pi)
            key(f"UpperArm_{side_ch}", f, rot_w=Euler((0.42 * fa, 0.0, 0.0)))
            key(f"Forearm_{side_ch}", f, rot_w=Euler((-0.35 * max(0.0, -fa) - 0.15, 0.0, 0.0)))
            key(f"Thigh_{side_ch}", f, rot_w=Euler((0.42 * ra, 0.0, 0.0)))
            key(f"Shin_{side_ch}", f, rot_w=Euler((-0.30 * max(0.0, ra), 0.0, 0.0)))
        for ti in range(TAIL_COUNT):
            tp = ph + ti * 0.55
            key(f"Tail{ti}_A", f, rot_w=Euler((-0.16 + 0.12 * math.sin(tp), 0.0, 0.22 * math.cos(tp))))
            key(f"Tail{ti}_B", f, rot_w=Euler((0.18 * math.sin(tp - 0.6), 0.0, 0.26 * math.cos(tp - 0.6))))
    push_nla("Walk", act, slot)

    # 3. Run (0.6s = 18 frames): sinister bounding predatory gallop
    act, slot = new_clip("Run")
    for si in range(10):
        t = si / 9.0
        f = int(round(t * 18))
        ph = t * math.tau
        bounce = 0.10 * math.sin(ph)
        pitch = 0.24 * math.cos(ph)
        key("Hip", f, loc_w=Vector((0.0, 0.04 * math.sin(ph), bounce)), rot_w=Euler((pitch, 0.0, 0.0)))
        key("Spine1", f, rot_w=Euler((-0.20 * math.cos(ph), 0.0, 0.0)))
        key("Spine2", f, rot_w=Euler((-0.18 * math.cos(ph), 0.0, 0.0)))
        key("Head", f, rot_w=Euler((-pitch * 0.6 + 0.08, 0.0, 0.0)))
        key("Jaw", f, rot_w=Euler((-0.24, 0.0, 0.0)))
        for side_ch, s_off in (("L", 0.0), ("R", 0.35)):
            fa = math.sin(ph + s_off)
            ra = math.sin(ph + s_off + math.pi * 0.85)
            key(f"UpperArm_{side_ch}", f, rot_w=Euler((0.72 * fa, 0.0, 0.0)))
            key(f"Forearm_{side_ch}", f, rot_w=Euler((-0.45 * max(0.0, -fa), 0.0, 0.0)))
            key(f"Thigh_{side_ch}", f, rot_w=Euler((0.75 * ra, 0.0, 0.0)))
            key(f"Shin_{side_ch}", f, rot_w=Euler((-0.45 * max(0.0, ra), 0.0, 0.0)))
            key(f"Ear_{side_ch}", f, rot_w=Euler((-0.30, 0.0, 0.0)))
        for ti in range(TAIL_COUNT):
            tp = ph + ti * 0.45
            key(f"Tail{ti}_A", f, rot_w=Euler((-0.38 + 0.14 * math.sin(tp), 0.0, 0.14 * math.cos(tp))))
            key(f"Tail{ti}_B", f, rot_w=Euler((-0.22 + 0.18 * math.sin(tp - 0.5), 0.0, 0.18 * math.cos(tp - 0.5))))
    push_nla("Run", act, slot)

    # 4. Attack (0.8s = 24 frames): coiled crouch -> fierce lunge & bite -> snap back
    act, slot = new_clip("Attack")
    atk_frames = [
        # (frame, hip_loc, hip_pitch, spine_flex, head_pitch, jaw_open, arm_swing, thigh_swing, tail_flare)
        (0,  Vector((0, 0.0, 0.0)),      0.0,   0.0,   0.0,  -0.12,  0.0,   0.0,   0.0),
        (6,  Vector((0, 0.16, -0.14)),  -0.24,  0.22,  0.15, -0.58, -0.45, -0.42, -0.25),  # coil back, wide open jaws!
        (11, Vector((0, -0.42, 0.14)),   0.26, -0.25, -0.10, -0.04,  0.88,  0.65,  0.32),  # LUNGE & SNAP BITE!
        (16, Vector((0, -0.24, 0.04)),   0.12, -0.10,  0.05, -0.22,  0.42,  0.25,  0.15),
        (24, Vector((0, 0.0, 0.0)),      0.0,   0.0,   0.0,  -0.12,  0.0,   0.0,   0.0),
    ]
    for f, h_loc, h_pit, sp_flx, hd_pit, jaw_a, arm_s, th_s, t_flr in atk_frames:
        key("Hip", f, loc_w=h_loc, rot_w=Euler((h_pit, 0.0, 0.0)))
        key("Spine1", f, rot_w=Euler((sp_flx, 0.0, 0.0)))
        key("Spine2", f, rot_w=Euler((sp_flx * 0.8, 0.0, 0.0)))
        key("Head", f, rot_w=Euler((hd_pit, 0.0, 0.0)))
        key("Jaw", f, rot_w=Euler((jaw_a, 0.0, 0.0)))
        for side_ch in ("L", "R"):
            key(f"UpperArm_{side_ch}", f, rot_w=Euler((arm_s, 0.0, 0.0)))
            key(f"Thigh_{side_ch}", f, rot_w=Euler((th_s, 0.0, 0.0)))
        for ti in range(TAIL_COUNT):
            fan_s = (ti - 3) / 3.0
            key(f"Tail{ti}_A", f, rot_w=Euler((t_flr, 0.0, fan_s * t_flr * 0.55)))
            key(f"Tail{ti}_B", f, rot_w=Euler((t_flr * 0.7, 0.0, fan_s * t_flr * 0.4)))
    push_nla("Attack", act, slot)

    # 5. Death (1.1s = 33 frames): collapses completely flat onto Z=0.0 (Godot Y=0.0)!
    act, slot = new_clip("Death")
    # Roll 84 degrees onto right side (Y rotation = +1.46 rad) and drop Hip Z down to 0.14m so body + tails lie on ground!
    death_frames = [
        (0,  Vector((0, 0.0, 0.0)),    Euler((0.0, 0.0, 0.0)),   0.0,   -0.12, 0.0,   0.0),
        (9,  Vector((0, 0.04, -0.18)), Euler((0.12, 0.45, 0.10)), 0.12,  -0.38, 0.25,  0.30),
        (21, Vector((0, 0.08, -0.44)), Euler((0.18, 1.28, 0.18)), 0.22,  -0.25, 0.50,  0.65),
        (33, Vector((0, 0.10, -0.50)), Euler((0.15, 1.46, 0.20)), 0.24,  -0.18, 0.58,  0.78),
    ]
    for f, h_loc, h_rot, sp_drop, jaw_a, limb_splay, tail_droop in death_frames:
        key("Hip", f, loc_w=h_loc, rot_w=h_rot)
        key("Spine1", f, rot_w=Euler((sp_drop * 0.4, 0.0, 0.0)))
        key("Spine2", f, rot_w=Euler((sp_drop * 0.5, 0.0, 0.0)))
        key("Neck", f, rot_w=Euler((sp_drop * 0.4, 0.0, 0.0)))
        key("Head", f, rot_w=Euler((sp_drop * 0.3, 0.0, 0.0)))
        key("Jaw", f, rot_w=Euler((jaw_a, 0.0, 0.0)))
        for side_ch, sx in (("L", -1.0), ("R", 1.0)):
            key(f"UpperArm_{side_ch}", f, rot_w=Euler((0.45 * limb_splay, sx * 0.25 * limb_splay, 0.0)))
            key(f"Forearm_{side_ch}", f, rot_w=Euler((0.30 * limb_splay, 0.0, 0.0)))
            key(f"Thigh_{side_ch}", f, rot_w=Euler((0.40 * limb_splay, sx * 0.22 * limb_splay, 0.0)))
            key(f"Shin_{side_ch}", f, rot_w=Euler((0.25 * limb_splay, 0.0, 0.0)))
        for ti in range(TAIL_COUNT):
            # Flatten raised tails backward/downward onto the ground plane alongside rolled body
            fan_s = (ti - 3) / 3.0
            key(f"Tail{ti}_A", f, rot_w=Euler((-tail_droop * 0.85, 0.0, -fan_s * tail_droop * 0.25)))
            key(f"Tail{ti}_B", f, rot_w=Euler((-tail_droop * 0.35, 0.0, 0.0)))
            key(f"Tail{ti}_C", f, rot_w=Euler((-tail_droop * 0.20, 0.0, 0.0)))
    push_nla("Death", act, slot)

    for pb in arm.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


def main() -> None:
    t_start = time.perf_counter()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_cycles_optix(bpy.context.scene)

    mats = build_materials()
    arm = build_armature()
    mesh_obj = build_yako_mesh(arm, mats)

    # Apply 1 level of Catmull-Clark Subsurf for silky sculpted fox anatomy (~22k tris)
    bpy.context.view_layer.objects.active = mesh_obj
    mesh_obj.select_set(True)
    amod = next((md for md in mesh_obj.modifiers if md.type == "ARMATURE"), None)
    if amod:
        mesh_obj.modifiers.remove(amod)
    sub = mesh_obj.modifiers.new("Yako_Subsurf", "SUBSURF")
    sub.subdivision_type = "CATMULL_CLARK"
    sub.levels = 1
    sub.render_levels = 1
    bpy.ops.object.modifier_apply(modifier=sub.name)
    mesh_obj.data.polygons.foreach_set("use_smooth", [True] * len(mesh_obj.data.polygons))
    new_amod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    new_amod.object = arm

    total_tris = sum(max(1, len(p.vertices) - 2) for p in mesh_obj.data.polygons)
    print(f"[Yako] Built sculpted Evil Yako/Nogitsune mesh: {total_tris:,} tris, {len(arm.data.bones)} bones", flush=True)

    tex_paths = unwrap_and_bake(mesh_obj)
    wire_baked_textures(mats, tex_paths)
    build_animations(arm)

    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    for im in list(bpy.data.images):
        if im.users == 0:
            bpy.data.images.remove(im)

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
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_skins=True,
        export_def_bones=False,
        export_rest_position_armature=True,
    )
    for attempt in range(10):
        try:
            os.replace(tmp_glb, OUT_GLB)
            break
        except PermissionError:
            time.sleep(0.4)

    sz = OUT_GLB.stat().st_size / (1024 * 1024)
    print(f"[Yako] Exported {OUT_GLB} ({sz:.2f} MB) in {time.perf_counter() - t_start:.1f}s", flush=True)


if __name__ == "__main__":
    main()
