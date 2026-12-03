"""
Build bespoke Blender 5.3 sculpted Lord Shen Imperial Japanese Dragon Cannon (unit_ozutsu)
and export lean GLB with Cycles-baked 2K PBR textures + 5 NLA animations (Idle, Walk, Run, Attack, Death).

Usage:
  blender --factory-startup --background --python godot_remaster/tools/godot_4k_pipeline/build_lord_shen_ozutsu.py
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
from mathutils import Euler, Matrix, Quaternion, Vector

ROOT = Path(__file__).resolve().parents[3]
OUT_GLB = ROOT / "godot_remaster" / "assets" / "raw_glb" / "units" / "unit_ozutsu.glb"
TEX_DIR = ROOT / "godot_remaster" / "assets" / "textures_4k" / "unit_ozutsu"

FPS = 40  # Exact t=0.15s (f6), t=0.25s (f10), t=1.00s (f40)
BAKE_RES = 2048
EXPORT_TEX_RES = 1024


# ---------------------------------------------------------------------------
# Cycles GPU Setup
# ---------------------------------------------------------------------------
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
    print(f"[Ozutsu] Cycles backend: {chosen}", flush=True)
    return chosen


# ---------------------------------------------------------------------------
# Procedural Materials (for high-res Cycles Bake)
# ---------------------------------------------------------------------------
def make_proc_mat(
    name: str,
    col_a: tuple[float, float, float],
    col_b: tuple[float, float, float],
    roughness: float,
    metallic: float,
    noise_scale: float = 16.0,
    bump_strength: float = 0.14,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    team_alpha: float = 1.0,
    voronoi: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-860, 120)

    if voronoi:
        tex = nt.nodes.new("ShaderNodeTexVoronoi")
        tex.feature = "F1"
        tex.inputs["Scale"].default_value = noise_scale
        tex.location = (-600, 220)
        nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
        fac = tex.outputs["Distance"]
    else:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = noise_scale
        tex.inputs["Detail"].default_value = 7.0
        tex.inputs["Roughness"].default_value = 0.62
        tex.location = (-600, 220)
        nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
        fac = tex.outputs["Fac"]

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.location = (-300, 220)
    mix.inputs["A"].default_value = (*col_a, 1.0)
    mix.inputs["B"].default_value = (*col_b, 1.0)
    nt.links.new(fac, mix.inputs["Factor"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    if bump_strength > 0.001:
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = 0.015
        bump.location = (-180, -140)
        nt.links.new(fac, bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    mat["team_alpha"] = float(team_alpha)
    mat["export_roughness"] = float(roughness)
    mat["export_metallic"] = float(metallic)
    mat["export_emission"] = list(emission) if emission else [0.0, 0.0, 0.0]
    mat["export_emission_strength"] = float(emission_strength)
    return mat


# ---------------------------------------------------------------------------
# BMesh Sculpting Primitives
# ---------------------------------------------------------------------------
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
        flute_count: int = 0,
        flute_amp: float = 0.0,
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
                nvec = (prev_n - tang * prev_n.dot(tang))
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
                if flute_count > 0 and flute_amp != 0.0:
                    r += flute_amp * r_base * math.cos(flute_count * ang)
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
            r0 = rings[0]
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((vc, r0[s2], r0[s]))
                f.material_index = mi
                f.smooth = True

        if cap_end and radii[-1] > 1e-5:
            vc = self.bm.verts.new(points[-1])
            self._weight_vert(vc, w_list[-1])
            rl = rings[-1]
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((vc, rl[s], rl[s2]))
                f.material_index = mi
                f.smooth = True

    def add_hollow_bore_tube(
        self,
        points: list[Vector],
        outer_radii: list[float],
        inner_radii: list[float],
        outer_mat: str,
        inner_mat: str,
        weights: dict[str, float],
        sides: int = 24,
        flute_count: int = 12,
        flute_amp: float = 0.055,
    ) -> None:
        """Build fluted outer barrel + deep recessed inner bore connected by muzzle lip."""
        n_pts = len(points)
        mi_out = self._mat(outer_mat)
        mi_in = self._mat(inner_mat)
        outer_rings: list[list[bmesh.types.BMVert]] = []
        inner_rings: list[list[bmesh.types.BMVert]] = []
        prev_n: Vector | None = None

        for i, pt in enumerate(points):
            if i == 0:
                tang = (points[1] - points[0]).normalized()
            elif i == n_pts - 1:
                tang = (points[-1] - points[-2]).normalized()
            else:
                tang = (points[i + 1] - points[i - 1]).normalized()
            if prev_n is None:
                nvec = tang.cross(Vector((0.0, 0.0, 1.0))).normalized()
            else:
                nvec = (prev_n - tang * prev_n.dot(tang)).normalized()
            bvec = tang.cross(nvec).normalized()
            prev_n = nvec

            t_norm = i / max(1, n_pts - 1)
            # Flutes run along the middle 75% of the barrel
            flute_env = math.sin(min(1.0, max(0.0, (t_norm - 0.08) / 0.80)) * math.pi) if 0.08 < t_norm < 0.88 else 0.0

            oring: list[bmesh.types.BMVert] = []
            iring: list[bmesh.types.BMVert] = []
            for s in range(sides):
                ang = math.tau * s / sides
                r_out = outer_radii[i] * (1.0 + flute_amp * flute_env * math.cos(flute_count * ang))
                off_o = nvec * (math.cos(ang) * r_out) + bvec * (math.sin(ang) * r_out)
                vo = self.bm.verts.new(pt + off_o)
                self._weight_vert(vo, weights)
                oring.append(vo)

                r_in = inner_radii[i]
                off_i = nvec * (math.cos(ang) * r_in) + bvec * (math.sin(ang) * r_in)
                vi = self.bm.verts.new(pt + off_i)
                self._weight_vert(vi, weights)
                iring.append(vi)

            outer_rings.append(oring)
            inner_rings.append(iring)

        # Outer faces
        for i in range(n_pts - 1):
            r0, r1 = outer_rings[i], outer_rings[i + 1]
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s]))
                f.material_index = mi_out
                f.smooth = True

        # Cap breech end
        vb = self.bm.verts.new(points[0])
        self._weight_vert(vb, weights)
        for s in range(sides):
            s2 = (s + 1) % sides
            f = self.bm.faces.new((vb, outer_rings[0][s2], outer_rings[0][s]))
            f.material_index = mi_out
            f.smooth = True

        # Muzzle front lip connecting outer_rings[-1] -> inner_rings[-1]
        ro_end = outer_rings[-1]
        ri_end = inner_rings[-1]
        for s in range(sides):
            s2 = (s + 1) % sides
            f = self.bm.faces.new((ro_end[s], ro_end[s2], ri_end[s2], ri_end[s]))
            f.material_index = mi_in
            f.smooth = True

        # Inner bore walls (reversed winding pointing inward)
        bore_start = max(1, int(n_pts * 0.45))
        for i in range(bore_start, n_pts - 1):
            r0, r1 = inner_rings[i], inner_rings[i + 1]
            for s in range(sides):
                s2 = (s + 1) % sides
                f = self.bm.faces.new((r0[s], r1[s], r1[s2], r0[s2]))
                f.material_index = mi_in
                f.smooth = True

        # Deep inner bore plug
        vp = self.bm.verts.new(points[bore_start])
        self._weight_vert(vp, weights)
        for s in range(sides):
            s2 = (s + 1) % sides
            f = self.bm.faces.new((vp, inner_rings[bore_start][s], inner_rings[bore_start][s2]))
            f.material_index = mi_in
            f.smooth = True

    def add_torus(
        self,
        center: Vector,
        axis: Vector,
        major_r: float,
        minor_r: float,
        mat_name: str,
        weights: dict[str, float],
        major_segs: int = 24,
        minor_segs: int = 8,
        profile_scale_ax: float = 1.0,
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
                pt = ring_ctr + rad_dir * (math.cos(b) * minor_r) + ax * (math.sin(b) * minor_r * profile_scale_ax)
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

    def add_sphere(
        self,
        center: Vector,
        radius: Vector | float,
        mat_name: str,
        weights: dict[str, float],
        segs: int = 16,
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

        # Bottom cap
        for si in range(segs):
            si2 = (si + 1) % segs
            f = self.bm.faces.new((v_bot, lat_rings[0][si2], lat_rings[0][si]))
            f.material_index = mi
            f.smooth = True
        # Middle quads
        for ri in range(len(lat_rings) - 1):
            r0, r1 = lat_rings[ri], lat_rings[ri + 1]
            for si in range(segs):
                si2 = (si + 1) % segs
                f = self.bm.faces.new((r0[si], r0[si2], r1[si2], r1[si]))
                f.material_index = mi
                f.smooth = True
        # Top cap
        rt = lat_rings[-1]
        for si in range(segs):
            si2 = (si + 1) % segs
            f = self.bm.faces.new((v_top, rt[si], rt[si2]))
            f.material_index = mi
            f.smooth = True

    def add_box(
        self,
        center: Vector,
        size: Vector,
        mat_name: str,
        weights: dict[str, float],
        bevel_amt: float = 0.012,
        rot_euler: Euler | None = None,
    ) -> None:
        mi = self._mat(mat_name)
        xform = Matrix.Translation(center)
        if rot_euler:
            xform = xform @ rot_euler.to_matrix().to_4x4()
        xform = xform @ Matrix.Diagonal((size.x, size.y, size.z, 1.0))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=xform)
        verts = res["verts"]
        for v in verts:
            self._weight_vert(v, weights)
        faces = list({f for v in verts for f in v.link_faces})
        edges = list({e for v in verts for e in v.link_edges})
        if bevel_amt > 1e-4:
            bev = bmesh.ops.bevel(
                self.bm,
                geom=edges,
                offset=bevel_amt,
                segments=2,
                profile=0.5,
                affect="EDGES",
            )
            for v in bev["verts"]:
                if v.is_valid:
                    self._weight_vert(v, weights)
            faces = list({f for v in verts if v.is_valid for f in v.link_faces} | {f for v in bev["verts"] if v.is_valid for f in v.link_faces} | {f for f in bev["faces"] if f.is_valid})
        for f in faces:
            if f.is_valid:
                f.material_index = mi
                f.smooth = True

    def add_prism_strip(
        self,
        profile_yz: list[tuple[float, float]],
        x_center: float,
        half_width: float,
        mat_name: str,
        weights: dict[str, float],
        bevel_amt: float = 0.012,
    ) -> None:
        """Extrude a 2D YZ polygon along X with crisp beveled edges (for stepped carriage cheeks)."""
        mi = self._mat(mat_name)
        v_l = [self.bm.verts.new(Vector((x_center - half_width, y, z))) for y, z in profile_yz]
        v_r = [self.bm.verts.new(Vector((x_center + half_width, y, z))) for y, z in profile_yz]
        for v in v_l + v_r:
            self._weight_vert(v, weights)

        f_l = self.bm.faces.new(list(reversed(v_l)))
        f_r = self.bm.faces.new(v_r)
        all_faces = [f_l, f_r]
        n = len(profile_yz)
        for i in range(n):
            i2 = (i + 1) % n
            f = self.bm.faces.new((v_l[i], v_l[i2], v_r[i2], v_r[i]))
            all_faces.append(f)

        bmesh.ops.recalc_face_normals(self.bm, faces=all_faces)
        edges = list({e for f in all_faces for e in f.edges})
        if bevel_amt > 1e-4:
            bev = bmesh.ops.bevel(
                self.bm,
                geom=edges,
                offset=bevel_amt,
                segments=2,
                profile=0.5,
                affect="EDGES",
            )
            for v in bev["verts"]:
                self._weight_vert(v, weights)
            all_faces.extend(bev["faces"])
        for f in all_faces:
            if f.is_valid:
                f.material_index = mi
                f.smooth = True

    def add_fin(
        self,
        pts: list[Vector],
        widths: list[float],
        thickness: float,
        mat_name: str,
        weights: dict[str, float],
        side_dir: Vector = Vector((1.0, 0.0, 0.0)),
    ) -> None:
        """Sculpted tapered dragon mane blade / crest fin."""
        mi = self._mat(mat_name)
        n = len(pts)
        rings: list[list[bmesh.types.BMVert]] = []
        for i, p in enumerate(pts):
            tang = (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
            up_n = side_dir.cross(tang)
            if up_n.length < 1e-5:
                up_n = Vector((0.0, 0.0, 1.0))
            else:
                up_n.normalize()
            w = widths[i]
            th = thickness * (1.0 - 0.65 * (i / max(1, n - 1)))
            ring = [
                self.bm.verts.new(p + up_n * w),
                self.bm.verts.new(p + side_dir * th),
                self.bm.verts.new(p - up_n * (w * 0.35)),
                self.bm.verts.new(p - side_dir * th),
            ]
            for v in ring:
                self._weight_vert(v, weights)
            rings.append(ring)

        for i in range(n - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(4):
                s2 = (s + 1) % 4
                f = self.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s]))
                f.material_index = mi
                f.smooth = True

        # Cap start & tip
        f0 = self.bm.faces.new(list(reversed(rings[0])))
        f0.material_index = mi
        f1 = self.bm.faces.new(rings[-1])
        f1.material_index = mi

    def commit(self) -> None:
        ngons = [f for f in self.bm.faces if len(f.verts) > 4]
        if ngons:
            bmesh.ops.triangulate(self.bm, faces=ngons)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(self.obj.data)
        self.bm.free()
        self.obj.data.polygons.foreach_set("use_smooth", [True] * len(self.obj.data.polygons))
        self.obj.data.validate(verbose=False)
        self.obj.data.update()


# ---------------------------------------------------------------------------
# Build Armature & Meshes
# ---------------------------------------------------------------------------
WHEEL_RADIUS = 0.38
WHEEL_POSITIONS = {
    "Wheel_FL": Vector((-0.74, -0.68, WHEEL_RADIUS)),
    "Wheel_FR": Vector((+0.74, -0.68, WHEEL_RADIUS)),
    "Wheel_RL": Vector((-0.74, +0.62, WHEEL_RADIUS)),
    "Wheel_RR": Vector((+0.74, +0.62, WHEEL_RADIUS)),
}
BARREL_PITCH_RAD = math.radians(11.0)
BARREL_AXIS = Vector((0.0, -math.cos(BARREL_PITCH_RAD), math.sin(BARREL_PITCH_RAD))).normalized()
BREECH_PT = Vector((0.0, 0.82, 0.72))
MUZZLE_PT = BREECH_PT + BARREL_AXIS * 2.65  # ~2.65m barrel length -> Y=-1.78, Z=1.23


def build_materials() -> list[bpy.types.Material]:
    return [
        make_proc_mat("Mat_Ozutsu_CrimsonLacquer", (0.58, 0.04, 0.04), (0.86, 0.11, 0.08), roughness=0.22, metallic=0.08, noise_scale=18.0, bump_strength=0.06),
        make_proc_mat("Mat_Ozutsu_BurnishedGold", (0.78, 0.56, 0.14), (1.00, 0.84, 0.30), roughness=0.20, metallic=0.94, noise_scale=24.0, bump_strength=0.10),
        make_proc_mat("Mat_Ozutsu_CastBronze", (0.34, 0.22, 0.10), (0.56, 0.38, 0.18), roughness=0.34, metallic=0.85, noise_scale=20.0, bump_strength=0.16),
        make_proc_mat("Mat_Ozutsu_BlackIron", (0.06, 0.06, 0.07), (0.14, 0.15, 0.17), roughness=0.42, metallic=0.80, noise_scale=26.0, bump_strength=0.18, voronoi=True),
        make_proc_mat("Mat_Ozutsu_IvoryFang", (0.88, 0.83, 0.70), (0.98, 0.95, 0.86), roughness=0.30, metallic=0.02, noise_scale=22.0, bump_strength=0.08),
        make_proc_mat("Mat_Ozutsu_EmberEye", (1.00, 0.32, 0.04), (1.00, 0.82, 0.16), roughness=0.15, metallic=0.0, noise_scale=14.0, bump_strength=0.04, emission=(1.0, 0.48, 0.08), emission_strength=4.2),
        make_proc_mat("Mat_Ozutsu_TeamTrim", (0.85, 0.85, 0.85), (1.0, 1.0, 1.0), roughness=0.52, metallic=0.04, noise_scale=18.0, bump_strength=0.12, team_alpha=0.0),
    ]


def build_armature() -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("Ozutsu_Armature")
    arm = bpy.data.objects.new("Ozutsu_Armature", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    b_root = eb.new("Cannon_Root")
    b_root.head = (0.0, 0.0, 0.0)
    b_root.tail = (0.0, 0.0, 0.65)
    b_root.use_deform = True

    b_recoil = eb.new("Barrel_Recoil")
    b_recoil.parent = b_root
    b_recoil.head = (0.0, 0.0, 0.88)
    b_recoil.tail = tuple(Vector((0.0, 0.0, 0.88)) + BARREL_AXIS * 0.75)
    b_recoil.use_deform = True

    b_muzzle = eb.new("Muzzle")
    b_muzzle.parent = b_recoil
    b_muzzle.head = tuple(MUZZLE_PT + BARREL_AXIS * 0.08)
    b_muzzle.tail = tuple(MUZZLE_PT + BARREL_AXIS * 0.38)
    b_muzzle.use_deform = True

    for wname, wpos in WHEEL_POSITIONS.items():
        bw = eb.new(wname)
        bw.parent = b_root
        bw.head = tuple(wpos)
        bw.tail = tuple(wpos + Vector((0.25, 0.0, 0.0)))
        bw.use_deform = True

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def build_cannon_hull(arm: bpy.types.Object, mats: list[bpy.types.Material]) -> bpy.types.Object:
    me = bpy.data.meshes.new("Ozutsu_Hull")
    obj = bpy.data.objects.new("Ozutsu_Hull", me)
    bpy.context.collection.objects.link(obj)
    obj.parent = arm
    amod = obj.modifiers.new("Armature", "ARMATURE")
    amod.object = arm
    for m in mats:
        me.materials.append(m)

    mb = MeshBuilder(obj)
    w_root = {"Cannon_Root": 1.0}
    w_barrel = {"Barrel_Recoil": 1.0}

    # =========================================================================
    # 1. FLUTED CAST-BRONZE & BLACKENED-IRON BARREL (~2.65m)
    # =========================================================================
    n_seg = 22
    b_pts = [BREECH_PT.lerp(MUZZLE_PT, i / (n_seg - 1)) for i in range(n_seg)]
    b_out_r = []
    b_in_r = []
    for i in range(n_seg):
        t = i / (n_seg - 1)
        if t < 0.10:
            r = 0.28 - 0.02 * (t / 0.10)
        elif t < 0.75:
            r = 0.26 - 0.055 * ((t - 0.10) / 0.65)
        else:
            # Flare toward dragon neck / muzzle collar
            u = (t - 0.75) / 0.25
            r = 0.205 + 0.048 * (u ** 1.3)
        b_out_r.append(r)
        b_in_r.append(0.145 if t > 0.40 else 0.12)

    mb.add_hollow_bore_tube(
        b_pts, b_out_r, b_in_r,
        outer_mat="Mat_Ozutsu_CastBronze",
        inner_mat="Mat_Ozutsu_BlackIron",
        weights=w_barrel,
        sides=24,
        flute_count=12,
        flute_amp=0.055,
    )

    # 5 Raised Burnished-Gold Reinforcement Rings + Rivets
    for frac, r_ring, minor_r in (
        (0.03, 0.295, 0.030),
        (0.22, 0.265, 0.024),
        (0.45, 0.242, 0.022),
        (0.68, 0.222, 0.022),
        (0.84, 0.238, 0.026),
    ):
        rc = BREECH_PT.lerp(MUZZLE_PT, frac)
        mb.add_torus(rc, BARREL_AXIS, r_ring, minor_r, "Mat_Ozutsu_BurnishedGold", w_barrel, major_segs=24, minor_segs=8, profile_scale_ax=1.35)
        # Decorative gold rivets around ring
        ref = Vector((0.0, 0.0, 1.0))
        u_ax = BARREL_AXIS.cross(ref).normalized()
        v_ax = BARREL_AXIS.cross(u_ax).normalized()
        for ri in range(10):
            a = math.tau * ri / 10.0
            rp = rc + (u_ax * math.cos(a) + v_ax * math.sin(a)) * (r_ring + minor_r * 0.9)
            mb.add_sphere(rp, 0.014, "Mat_Ozutsu_BurnishedGold", w_barrel, segs=6, rings=4)

    # Ornate Engraved Breech Cascabel Knob + Touch-Hole Ember Vent
    breech_back = BREECH_PT - BARREL_AXIS * 0.04
    mb.add_torus(breech_back, BARREL_AXIS, 0.20, 0.035, "Mat_Ozutsu_BurnishedGold", w_barrel, major_segs=20, minor_segs=8)
    mb.add_tube(
        [breech_back, breech_back - BARREL_AXIS * 0.14, breech_back - BARREL_AXIS * 0.22],
        [0.16, 0.075, 0.095],
        "Mat_Ozutsu_CastBronze",
        w_barrel,
        sides=14,
    )
    mb.add_sphere(breech_back - BARREL_AXIS * 0.30, 0.115, "Mat_Ozutsu_BurnishedGold", w_barrel, segs=16, rings=10)
    # Touch hole vent + glowing fuse spark
    vent_pos = BREECH_PT + BARREL_AXIS * 0.18 + Vector((0.0, 0.0, 0.275))
    mb.add_torus(vent_pos, Vector((0.0, 0.0, 1.0)), 0.042, 0.016, "Mat_Ozutsu_BurnishedGold", w_barrel, major_segs=12, minor_segs=6)
    mb.add_sphere(vent_pos + Vector((0.0, 0.0, 0.015)), 0.030, "Mat_Ozutsu_EmberEye", w_barrel, segs=10, rings=6)

    # Heavy Bronze Trunnions mounting barrel into carriage brackets
    trunnion_ctr = BREECH_PT.lerp(MUZZLE_PT, 0.33)  # Y ~ -0.04, Z ~ 0.88
    mb.add_tube(
        [trunnion_ctr + Vector((-0.44, 0.0, 0.0)), trunnion_ctr + Vector((0.44, 0.0, 0.0))],
        [0.088, 0.088],
        "Mat_Ozutsu_CastBronze",
        w_barrel,
        sides=14,
        up_hint=Vector((0.0, 0.0, 1.0)),
    )
    for sx in (-1.0, 1.0):
        mb.add_torus(trunnion_ctr + Vector((sx * 0.41, 0.0, 0.0)), Vector((1.0, 0.0, 0.0)), 0.092, 0.018, "Mat_Ozutsu_BurnishedGold", w_barrel, major_segs=14, minor_segs=6)

    # =========================================================================
    # 2. ROARING LORD SHEN DRAGON HEAD MUZZLE (+Z forward / -Y Blender!)
    # =========================================================================
    # Basis aligned with barrel forward (BARREL_AXIS) and right (+X)
    fwd = BARREL_AXIS
    right = Vector((1.0, 0.0, 0.0))
    up_b = right.cross(fwd).normalized()

    def mpt(dx: float, dfwd: float, dup: float) -> Vector:
        return MUZZLE_PT + right * dx + fwd * dfwd + up_b * dup

    # Upper Dragon Cranium & Broad Arching Snout (over the bore)
    mb.add_tube(
        [mpt(0.0, -0.20, 0.14), mpt(0.0, -0.02, 0.21), mpt(0.0, 0.16, 0.22), mpt(0.0, 0.30, 0.18)],
        [0.24, 0.27, 0.22, 0.16],
        "Mat_Ozutsu_CastBronze",
        w_barrel,
        sides=14,
        flatten_x=1.18,
        flatten_z=0.62,
        up_hint=up_b,
    )
    # Upper snout lip bridge & flared nostrils
    mb.add_tube(
        [mpt(0.0, 0.18, 0.16), mpt(0.0, 0.34, 0.15), mpt(0.0, 0.38, 0.12)],
        [0.18, 0.17, 0.12],
        "Mat_Ozutsu_BurnishedGold",
        w_barrel,
        sides=12,
        flatten_x=1.22,
        flatten_z=0.55,
        up_hint=up_b,
    )
    for sx in (-1.0, 1.0):
        # Flared dragon nostril scrolls
        mb.add_torus(mpt(sx * 0.085, 0.33, 0.185), Vector((sx * 0.25, -0.8, 0.4)).normalized(), 0.045, 0.018, "Mat_Ozutsu_BurnishedGold", w_barrel, major_segs=12, minor_segs=6)
        mb.add_sphere(mpt(sx * 0.085, 0.35, 0.18), 0.024, "Mat_Ozutsu_BlackIron", w_barrel, segs=8, rings=6)

        # Cheek armor plates curving around bore sides
        mb.add_tube(
            [mpt(sx * 0.20, -0.18, 0.02), mpt(sx * 0.23, 0.02, 0.05), mpt(sx * 0.20, 0.20, 0.08)],
            [0.10, 0.11, 0.075],
            "Mat_Ozutsu_CastBronze",
            w_barrel,
            sides=10,
            flatten_x=0.65,
            flatten_z=1.1,
            up_hint=up_b,
        )

        # Fierce Glowing Ember-Gold Dragon Eyes under furrowed brows
        eye_p = mpt(sx * 0.175, 0.06, 0.195)
        mb.add_sphere(eye_p, Vector((0.042, 0.058, 0.036)), "Mat_Ozutsu_EmberEye", w_barrel, segs=12, rings=8, rot_euler=Euler((0.15, sx * 0.28, -sx * 0.25)))
        # Eye dark pupil slit
        mb.add_sphere(eye_p + right * (sx * 0.025) + fwd * 0.022, Vector((0.018, 0.012, 0.030)), "Mat_Ozutsu_BlackIron", w_barrel, segs=8, rings=6)

        # Flared Gilded Bronze Brow Ridges (Lord Shen angular flame brow!)
        mb.add_fin(
            [mpt(sx * 0.11, 0.19, 0.23), mpt(sx * 0.19, 0.06, 0.265), mpt(sx * 0.25, -0.12, 0.31), mpt(sx * 0.28, -0.28, 0.33)],
            [0.045, 0.075, 0.068, 0.016],
            0.026,
            "Mat_Ozutsu_BurnishedGold",
            w_barrel,
            side_dir=Vector((sx * 0.85, 0.0, 0.52)).normalized(),
        )

        # Swept Golden Dragon Horns curving majestically up & back over barrel
        horn_pts = [
            mpt(sx * 0.13, -0.06, 0.26),
            mpt(sx * 0.20, -0.24, 0.38),
            mpt(sx * 0.25, -0.48, 0.45),
            mpt(sx * 0.23, -0.74, 0.43),
            mpt(sx * 0.18, -0.94, 0.36),
        ]
        mb.add_tube(horn_pts, [0.052, 0.044, 0.034, 0.022, 0.008], "Mat_Ozutsu_BurnishedGold", w_barrel, sides=10, flute_count=6, flute_amp=0.06, up_hint=up_b)
        # Secondary horn tine
        tine_pts = [horn_pts[1], mpt(sx * 0.27, -0.34, 0.50), mpt(sx * 0.30, -0.46, 0.58)]
        mb.add_tube(tine_pts, [0.026, 0.018, 0.006], "Mat_Ozutsu_BurnishedGold", w_barrel, sides=8, up_hint=up_b)

        # Long Curling Dragon Whiskers / Barbels sweeping along barrel flanks
        whisk_pts = [
            mpt(sx * 0.16, 0.26, 0.13),
            mpt(sx * 0.27, 0.16, 0.08),
            mpt(sx * 0.31, -0.08, 0.12),
            mpt(sx * 0.28, -0.36, 0.18),
            mpt(sx * 0.24, -0.62, 0.14),
        ]
        mb.add_tube(whisk_pts, [0.020, 0.017, 0.014, 0.010, 0.004], "Mat_Ozutsu_BurnishedGold", w_barrel, sides=8, up_hint=up_b)

        # Swept Side Mane Fins along barrel cheeks (3 overlapping blades per side)
        for mi_idx, d_f in enumerate((-0.24, -0.44, -0.64)):
            mane_pts = [
                mpt(sx * 0.22, d_f + 0.06, 0.06),
                mpt(sx * 0.31, d_f - 0.10, 0.10 + mi_idx * 0.02),
                mpt(sx * 0.34, d_f - 0.28, 0.14 + mi_idx * 0.02),
            ]
            mb.add_fin(mane_pts, [0.065, 0.085, 0.015], 0.022, "Mat_Ozutsu_CastBronze" if mi_idx % 2 else "Mat_Ozutsu_BurnishedGold", w_barrel, side_dir=Vector((sx * 0.7, 0.0, 0.7)).normalized())

        # Upper Fangs (large curved canine + 3 serrated side teeth)
        uf_base = mpt(sx * 0.135, 0.25, 0.08)
        mb.add_tube(
            [uf_base, uf_base - up_b * 0.07 + fwd * 0.015, uf_base - up_b * 0.13 + fwd * 0.005],
            [0.026, 0.016, 0.003],
            "Mat_Ozutsu_IvoryFang",
            w_barrel,
            sides=8,
            up_hint=fwd,
        )
        for ti, df_t in enumerate((0.15, 0.07, -0.01)):
            tp = mpt(sx * 0.145, df_t, 0.07)
            mb.add_tube([tp, tp - up_b * 0.065], [0.018, 0.003], "Mat_Ozutsu_IvoryFang", w_barrel, sides=6, up_hint=fwd)

    # Dorsal Dragon Mane Crest (7 swept blades running back along barrel crown!)
    for di in range(6):
        df = -0.05 - di * 0.16
        c_pts = [
            mpt(0.0, df + 0.05, 0.23),
            mpt(0.0, df - 0.10, 0.36 - di * 0.012),
            mpt(0.0, df - 0.28, 0.41 - di * 0.016),
        ]
        mb.add_fin(c_pts, [0.065, 0.095, 0.016], 0.024, "Mat_Ozutsu_BurnishedGold" if di % 2 == 0 else "Mat_Ozutsu_CastBronze", w_barrel, side_dir=right)

    # Roaring Open Lower Jaw (angled open -25 deg below the bore!)
    mb.add_tube(
        [mpt(0.0, -0.14, -0.14), mpt(0.0, 0.05, -0.22), mpt(0.0, 0.22, -0.27), mpt(0.0, 0.34, -0.28)],
        [0.19, 0.20, 0.16, 0.11],
        "Mat_Ozutsu_CastBronze",
        w_barrel,
        sides=12,
        flatten_x=1.18,
        flatten_z=0.52,
        up_hint=up_b,
    )
    # Gilded lower jaw rim & chin beard spike
    mb.add_tube(
        [mpt(0.0, 0.24, -0.28), mpt(0.0, 0.36, -0.30), mpt(0.0, 0.22, -0.39)],
        [0.09, 0.065, 0.014],
        "Mat_Ozutsu_BurnishedGold",
        w_barrel,
        sides=10,
        up_hint=up_b,
    )
    for sx in (-1.0, 1.0):
        # Lower jaw lateral horn flanges
        mb.add_fin(
            [mpt(sx * 0.15, -0.02, -0.22), mpt(sx * 0.22, -0.16, -0.25), mpt(sx * 0.25, -0.30, -0.24)],
            [0.045, 0.055, 0.012],
            0.018,
            "Mat_Ozutsu_BurnishedGold",
            w_barrel,
            side_dir=Vector((sx * 0.8, 0.0, -0.5)).normalized(),
        )
        # Lower Canine Fangs + serrated teeth
        lf_base = mpt(sx * 0.10, 0.24, -0.22)
        mb.add_tube(
            [lf_base, lf_base + up_b * 0.065 + fwd * 0.01, lf_base + up_b * 0.115],
            [0.023, 0.014, 0.003],
            "Mat_Ozutsu_IvoryFang",
            w_barrel,
            sides=8,
            up_hint=fwd,
        )
        for df_t in (0.14, 0.06, -0.02):
            tp = mpt(sx * 0.12, df_t, -0.19)
            mb.add_tube([tp, tp + up_b * 0.055], [0.016, 0.003], "Mat_Ozutsu_IvoryFang", w_barrel, sides=6, up_hint=fwd)

    # =========================================================================
    # 3. STEPPED CRIMSON VERMILION-LACQUER & GOLD SIEGE CARRIAGE (Cannon_Root)
    # =========================================================================
    # Stepped Sengoku naval/siege carriage cheek profile (in YZ plane)
    cheek_profile = [
        (-0.88, 0.34),  # Front lower breast
        (-0.88, 0.90),  # Front upper trunnion wall
        (-0.18, 0.90),  # Top trunnion deck
        (-0.18, 0.72),  # Step 1 down
        (0.28, 0.72),   # Mid step
        (0.28, 0.54),   # Step 2 down
        (0.72, 0.54),   # Rear step
        (1.06, 0.34),   # Trail slope
        (1.06, 0.10),   # Rear trail spade heel
        (0.76, 0.10),   # Trail underside
        (0.55, 0.30),   # Rear axle cutout clearance
        (-0.62, 0.30),  # Bottom beam
    ]
    for sx in (-1.0, 1.0):
        cx = sx * 0.32
        mb.add_prism_strip(cheek_profile, cx, 0.058, "Mat_Ozutsu_CrimsonLacquer", w_root, bevel_amt=0.012)

        # Bronze Trunnion Cap Brackets bolted onto top cheek deck
        mb.add_box(Vector((cx, trunnion_ctr.y, 0.92)), Vector((0.14, 0.24, 0.08)), "Mat_Ozutsu_CastBronze", w_root, bevel_amt=0.012)
        mb.add_torus(Vector((cx, trunnion_ctr.y, 0.89)), Vector((1.0, 0.0, 0.0)), 0.098, 0.022, "Mat_Ozutsu_BurnishedGold", w_root, major_segs=14, minor_segs=6)

        # Gold Filigree Corner Plates & Step Brackets
        for py, pz, sy_sz, sz_sz in (
            (-0.86, 0.62, 0.06, 0.56),   # Front breast vertical plate
            (-0.18, 0.81, 0.06, 0.19),   # Step 1 riser plate
            (0.28, 0.63, 0.06, 0.19),    # Step 2 riser plate
            (0.72, 0.44, 0.12, 0.18),    # Step 3 corner plate
        ):
            mb.add_box(Vector((cx, py, pz)), Vector((0.132, sy_sz, sz_sz)), "Mat_Ozutsu_BurnishedGold", w_root, bevel_amt=0.008)

        # Horizontal gold trim rails along cheek outer edge
        mb.add_box(Vector((sx * 0.382, -0.52, 0.86)), Vector((0.022, 0.66, 0.055)), "Mat_Ozutsu_BurnishedGold", w_root, bevel_amt=0.006)
        mb.add_box(Vector((sx * 0.382, 0.05, 0.68)), Vector((0.022, 0.44, 0.055)), "Mat_Ozutsu_BurnishedGold", w_root, bevel_amt=0.006)
        mb.add_box(Vector((sx * 0.382, 0.50, 0.50)), Vector((0.022, 0.42, 0.055)), "Mat_Ozutsu_BurnishedGold", w_root, bevel_amt=0.006)

        # Imperial Gold Kamon Medallion on outer cheek
        med_c = Vector((sx * 0.386, -0.46, 0.60))
        mb.add_torus(med_c, Vector((1.0, 0.0, 0.0)), 0.125, 0.020, "Mat_Ozutsu_BurnishedGold", w_root, major_segs=18, minor_segs=6)
        mb.add_sphere(med_c, Vector((0.028, 0.068, 0.068)), "Mat_Ozutsu_BurnishedGold", w_root, segs=12, rings=8)

        # Rear Forged-Iron Trail Spades / Drag Shoes
        mb.add_box(Vector((cx, 1.04, 0.12)), Vector((0.14, 0.16, 0.12)), "Mat_Ozutsu_BlackIron", w_root, bevel_amt=0.010)
        mb.add_box(Vector((cx, 1.12, 0.06)), Vector((0.15, 0.10, 0.08)), "Mat_Ozutsu_BlackIron", w_root, bevel_amt=0.008)

    # Cross-Transoms uniting left & right cheeks (below barrel recoil clearance!)
    for ty, tz, sy, sz in (
        (-0.80, 0.50, 0.14, 0.34),
        (-0.10, 0.42, 0.16, 0.22),
        (0.62, 0.36, 0.16, 0.18),
        (0.96, 0.20, 0.14, 0.16),
    ):
        mb.add_box(Vector((0.0, ty, tz)), Vector((0.56, sy, sz)), "Mat_Ozutsu_CrimsonLacquer", w_root, bevel_amt=0.010)
        mb.add_box(Vector((0.0, ty, tz)), Vector((0.58, sy * 0.45, sz + 0.02)), "Mat_Ozutsu_BurnishedGold", w_root, bevel_amt=0.006)

    # Heavy Forged-Iron Front & Rear Axles
    for ay in (-0.68, 0.62):
        mb.add_tube(
            [Vector((-0.82, ay, WHEEL_RADIUS)), Vector((0.82, ay, WHEEL_RADIUS))],
            [0.056, 0.056],
            "Mat_Ozutsu_BlackIron",
            w_root,
            sides=12,
            up_hint=Vector((0.0, 0.0, 1.0)),
        )
        # Iron axle pillow blocks under carriage cheeks
        for sx in (-1.0, 1.0):
            mb.add_box(Vector((sx * 0.32, ay, 0.38)), Vector((0.14, 0.15, 0.14)), "Mat_Ozutsu_BlackIron", w_root, bevel_amt=0.010)

    # =========================================================================
    # 4. HERALDIC CLAN SASHIMONO BANNER (Team Color alpha=0.0 on fabric!)
    # =========================================================================
    pole_x, pole_y = -0.44, 0.56
    mb.add_tube([Vector((pole_x, pole_y, 0.34)), Vector((pole_x, pole_y, 1.48))], [0.022, 0.016], "Mat_Ozutsu_BlackIron", w_root, sides=8)
    mb.add_tube([Vector((pole_x, pole_y, 1.46)), Vector((pole_x, pole_y + 0.32, 1.46))], [0.014, 0.012], "Mat_Ozutsu_BurnishedGold", w_root, sides=6)
    mb.add_sphere(Vector((pole_x, pole_y, 1.52)), 0.032, "Mat_Ozutsu_BurnishedGold", w_root, segs=10, rings=6)
    # Team-dyed sashimono banner cloth (vertical slab with gentle wave)
    mb.add_box(Vector((pole_x, pole_y + 0.17, 1.12)), Vector((0.018, 0.28, 0.64)), "Mat_Ozutsu_TeamTrim", w_root, bevel_amt=0.005, rot_euler=Euler((0.04, 0.0, 0.08)))
    # Team-dyed heraldic trim apron bands on front cheeks
    for sx in (-1.0, 1.0):
        mb.add_box(Vector((sx * 0.386, -0.70, 0.60)), Vector((0.016, 0.12, 0.34)), "Mat_Ozutsu_TeamTrim", w_root, bevel_amt=0.005)

    # =========================================================================
    # 5. SIDE-REAR AMMO RACK + PYRAMID STACK OF 4 EXPLOSIVE CANNONBALLS
    # =========================================================================
    rack_c = Vector((0.46, 0.24, 0.46))
    # Cantilevered crimson-lacquer & gold ammo tray
    mb.add_box(rack_c, Vector((0.34, 0.38, 0.05)), "Mat_Ozutsu_CrimsonLacquer", w_root, bevel_amt=0.008)
    mb.add_box(rack_c + Vector((0.0, 0.0, 0.025)), Vector((0.36, 0.40, 0.03)), "Mat_Ozutsu_BurnishedGold", w_root, bevel_amt=0.006)
    # Support struts down to rear axle/cheek
    mb.add_tube([Vector((0.34, 0.16, 0.34)), rack_c + Vector((0.10, -0.10, -0.02))], [0.024, 0.020], "Mat_Ozutsu_BlackIron", w_root, sides=8)
    mb.add_tube([Vector((0.34, 0.34, 0.34)), rack_c + Vector((0.10, +0.10, -0.02))], [0.024, 0.020], "Mat_Ozutsu_BlackIron", w_root, sides=8)

    # Pyramid stack of 4 black-iron explosive cannonballs with burning-red/gold bands
    r_ball = 0.095
    dx_b = r_ball * 1.02
    dz_top = r_ball * 1.48
    ball_offsets = [
        Vector((-dx_b * 0.55, -dx_b * 0.85, r_ball + 0.03)),
        Vector((+dx_b * 0.90, -dx_b * 0.15, r_ball + 0.03)),
        Vector((-dx_b * 0.55, +dx_b * 0.85, r_ball + 0.03)),
        Vector((-dx_b * 0.08, 0.0, r_ball + 0.03 + dz_top)),
    ]
    for bi, boff in enumerate(ball_offsets):
        bp = rack_c + boff
        mb.add_sphere(bp, r_ball, "Mat_Ozutsu_BlackIron", w_root, segs=14, rings=10)
        band_ax = Vector((0.25 if bi % 2 else -0.25, 0.3, 1.0)).normalized()
        mb.add_torus(bp, band_ax, r_ball * 0.99, 0.015, "Mat_Ozutsu_BurnishedGold", w_root, major_segs=16, minor_segs=6)
        mb.add_torus(bp, band_ax, r_ball * 1.01, 0.008, "Mat_Ozutsu_EmberEye", w_root, major_segs=16, minor_segs=6)

    mb.commit()
    return obj


def build_wheel_mesh(name: str, bone_name: str, arm: bpy.types.Object, mats: list[bpy.types.Material]) -> bpy.types.Object:
    """Build a crisp spoked crimson-lacquer & iron-rimmed cannon wheel centered at local (0,0,0), radius 0.38m."""
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    for m in mats:
        me.materials.append(m)

    mb = MeshBuilder(obj)
    # Build in local wheel coordinates where axle is X and wheel lies in YZ plane, radius = 0.38m!
    w_empty: dict[str, float] = {}
    ax_x = Vector((1.0, 0.0, 0.0))

    # Outer forged-iron tire rim: major_r=0.355 + minor_r=0.025 => 0.380m exact!
    mb.add_torus(Vector((0.0, 0.0, 0.0)), ax_x, 0.355, 0.025, "Mat_Ozutsu_BlackIron", w_empty, major_segs=24, minor_segs=8, profile_scale_ax=2.1)
    # Crimson vermilion lacquer wooden felloe ring inside tire
    mb.add_torus(Vector((0.0, 0.0, 0.0)), ax_x, 0.305, 0.032, "Mat_Ozutsu_CrimsonLacquer", w_empty, major_segs=24, minor_segs=8, profile_scale_ax=1.65)
    # Inner burnished gold decorative rim ring
    mb.add_torus(Vector((0.0, 0.0, 0.0)), ax_x, 0.272, 0.012, "Mat_Ozutsu_BurnishedGold", w_empty, major_segs=24, minor_segs=6)

    # 8 tapered crimson-lacquer spokes + iron tire rivets
    for si in range(8):
        ang = math.tau * si / 8.0
        dir_yz = Vector((0.0, math.cos(ang), math.sin(ang)))
        mb.add_tube(
            [dir_yz * 0.075, dir_yz * 0.295],
            [0.026, 0.020],
            "Mat_Ozutsu_CrimsonLacquer",
            w_empty,
            sides=8,
            up_hint=ax_x,
        )
        # Gold spoke collar near felloe
        mb.add_torus(dir_yz * 0.25, dir_yz, 0.024, 0.008, "Mat_Ozutsu_BurnishedGold", w_empty, major_segs=10, minor_segs=5)
        # Iron tire rivet stud
        mb.add_sphere(dir_yz * 0.376, 0.013, "Mat_Ozutsu_BurnishedGold", w_empty, segs=6, rings=4)

    # Heavy carved crimson-lacquer & gold lotus wheel hub
    mb.add_tube([Vector((-0.075, 0.0, 0.0)), Vector((0.075, 0.0, 0.0))], [0.088, 0.088], "Mat_Ozutsu_CrimsonLacquer", w_empty, sides=14)
    sign_x = -1.0 if "_FL" in name or "_RL" in name else 1.0
    mb.add_torus(Vector((sign_x * 0.068, 0.0, 0.0)), ax_x, 0.072, 0.016, "Mat_Ozutsu_BurnishedGold", w_empty, major_segs=14, minor_segs=6)
    mb.add_sphere(Vector((sign_x * 0.088, 0.0, 0.0)), 0.042, "Mat_Ozutsu_BurnishedGold", w_empty, segs=10, rings=6)

    mb.commit()

    # Bone-parent directly to Wheel_FL/FR/RL/RR so BoneAttachment3D + OzutsuWheel_* works natively!
    obj.parent = arm
    obj.parent_type = "BONE"
    obj.parent_bone = bone_name
    # Clear bone-tail offset so wheel sits centered on bone HEAD (exact WHEEL_POSITIONS)!
    bone_len = arm.data.bones[bone_name].length
    obj.matrix_parent_inverse = Matrix.Translation((0.0, -bone_len, 0.0))
    return obj


# ---------------------------------------------------------------------------
# UV Packing + Cycles 2K Texture Bake + Embedded WEBP Material Wiring
# ---------------------------------------------------------------------------
def unwrap_and_bake(meshes: list[bpy.types.Object]) -> dict[str, Path]:
    t0 = time.perf_counter()
    for m in meshes:
        if "UVMap" in m.data.uv_layers:
            m.data.uv_layers.remove(m.data.uv_layers["UVMap"])
        uv = m.data.uv_layers.new(name="UVMap")
        uv.active = True
        uv.active_render = True

    bpy.context.scene.tool_settings.use_uv_select_sync = True
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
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

    # Build a temporary unified BakeProxy mesh at rest pose so AO & Normals bake cleanly together
    deps = bpy.context.evaluated_depsgraph_get()
    proxy_bm = bmesh.new()
    mat_map: list[bpy.types.Material] = []
    for m in meshes:
        for sl in m.material_slots:
            if sl.material and sl.material not in mat_map:
                mat_map.append(sl.material)

    for m in meshes:
        ev = m.evaluated_get(deps)
        tmp = ev.to_mesh()
        tmp_bm = bmesh.new()
        tmp_bm.from_mesh(tmp)
        bmesh.ops.transform(tmp_bm, matrix=m.matrix_world, verts=tmp_bm.verts)
        slot_remap = [mat_map.index(sl.material) for sl in m.material_slots]
        for f in tmp_bm.faces:
            f.material_index = slot_remap[f.material_index]
        tmp_me = bpy.data.meshes.new("__tmp_proxy_part")
        tmp_bm.to_mesh(tmp_me)
        tmp_bm.free()
        proxy_bm.from_mesh(tmp_me)
        bpy.data.meshes.remove(tmp_me)
        ev.to_mesh_clear()

    proxy_me = bpy.data.meshes.new("__Ozutsu_BakeProxy")
    proxy_bm.to_mesh(proxy_me)
    proxy_bm.free()
    proxy = bpy.data.objects.new("__Ozutsu_BakeProxy", proxy_me)
    bpy.context.collection.objects.link(proxy)
    for orig_mat in mat_map:
        cm = orig_mat.copy()
        cm["team_alpha"] = orig_mat.get("team_alpha", 1.0)
        cm["export_emission_strength"] = orig_mat.get("export_emission_strength", 0.0)
        proxy_me.materials.append(cm)

    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = (o != proxy)

    bake_img = bpy.data.images.new("__BakeBuf", width=BAKE_RES, height=BAKE_RES, alpha=True, float_buffer=True, is_data=True)
    bake_img.colorspace_settings.name = "Non-Color"

    def wire_bake_target(mat: bpy.types.Material) -> bpy.types.ShaderNodeTexImage:
        nt = mat.node_tree
        img_node = next((n for n in nt.nodes if n.type == "TEX_IMAGE" and n.name == "__BakeNode"), None)
        if img_node is None:
            img_node = nt.nodes.new("ShaderNodeTexImage")
            img_node.name = "__BakeNode"
            img_node.location = (420, 260)
        img_node.image = bake_img
        for n in nt.nodes:
            n.select = False
        img_node.select = True
        nt.nodes.active = img_node
        return img_node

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

    proxy_mats = [sl.material for sl in proxy.material_slots]
    for cm in proxy_mats:
        wire_bake_target(cm)

    # 1. Tangent-Space Normal (using BSDF + procedural Bump)
    print("[Ozutsu] Baking 1/4 Normal...", flush=True)
    nrm_arr = run_bake("NORMAL", 1)[:, :, :3]
    nx = nrm_arr[:, :, 0] * 2.0 - 1.0
    ny = nrm_arr[:, :, 1] * 2.0 - 1.0
    nz = np.maximum(nrm_arr[:, :, 2] * 2.0 - 1.0, 0.05)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nrm_clean = np.stack(((nx / nlen) * 0.5 + 0.5, (ny / nlen) * 0.5 + 0.5, (nz / nlen) * 0.5 + 0.5), axis=-1)

    # Helper to route custom scalar/color to Surface output via Emission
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
            elif mode == "alpha":
                a = float(cm.get("team_alpha", 1.0))
                em.inputs["Color"].default_value = (a, a, a, 1.0)
            elif mode == "emission":
                es = float(cm.get("export_emission_strength", 0.0))
                if es > 0.01:
                    ec = cm.get("export_emission", [1.0, 0.5, 0.1])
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
                    ao_n.inputs["Distance"].default_value = 0.42
                    ao_n.location = (-20, 260)
                nt.links.new(ao_n.outputs["AO"], em.inputs["Color"])
            nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    # 2. Albedo
    print("[Ozutsu] Baking 2/4 Albedo & Team Alpha...", flush=True)
    set_emit_mode("albedo")
    alb_lin = run_bake("EMIT", 1)[:, :, :3]
    set_emit_mode("alpha")
    alpha_arr = np.clip(run_bake("EMIT", 1)[:, :, 0], 0.0, 1.0)

    # 3. Emission
    print("[Ozutsu] Baking 3/4 Emission...", flush=True)
    set_emit_mode("emission")
    em_lin = run_bake("EMIT", 1)[:, :, :3]

    # 4. Contact AO
    print("[Ozutsu] Baking 4/4 Contact AO...", flush=True)
    set_emit_mode("ao")
    ao_raw = np.clip(run_bake("EMIT", 4)[:, :, 0], 0.0, 1.0)
    ao = np.clip(0.32 + 0.68 * ao_raw, 0.32, 1.0)

    # Linear -> sRGB for Albedo & Emission, apply crisp contact AO into Albedo
    def lin_to_srgb(x: np.ndarray) -> np.ndarray:
        x = np.clip(x, 0.0, 1.0)
        return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0 / 2.4) - 0.055)

    alb_srgb = lin_to_srgb(alb_lin) * (0.45 + 0.55 * ao[:, :, None])
    alb_rgba = np.ones((BAKE_RES, BAKE_RES, 4), dtype=np.float32)
    alb_rgba[:, :, :3] = np.clip(alb_srgb, 0.0, 1.0)
    alb_rgba[:, :, 3] = np.where(alpha_arr < 0.5, 0.0, 1.0)

    em_srgb = lin_to_srgb(em_lin)

    TEX_DIR.mkdir(parents=True, exist_ok=True)

    def save_png(arr: np.ndarray, path: Path, is_rgba: bool, is_srgb: bool) -> Path:
        h, w = arr.shape[:2]
        img = bpy.data.images.new(f"__save_{path.stem}", width=w, height=h, alpha=is_rgba, float_buffer=False)
        img.colorspace_settings.name = "sRGB" if is_srgb else "Non-Color"
        if not is_rgba and arr.shape[2] == 3:
            rgba = np.ones((h, w, 4), dtype=np.float32)
            rgba[:, :, :3] = arr
        else:
            rgba = arr
        img.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).ravel())
        img.filepath_raw = str(path)
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
        return path

    p_alb = save_png(alb_rgba, TEX_DIR / "albedo.png", True, True)
    p_nrm = save_png(nrm_clean, TEX_DIR / "normal.png", False, False)
    p_em = save_png(em_srgb, TEX_DIR / "emission.png", False, True)

    # Cleanup proxy
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.meshes.remove(proxy_me)
    for cm in proxy_mats:
        bpy.data.materials.remove(cm)
    bpy.data.images.remove(bake_img)
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = False

    print(f"[Ozutsu] Bake finished in {time.perf_counter() - t0:.1f}s", flush=True)
    return {"albedo": p_alb, "normal": p_nrm, "emission": p_em}


def wire_baked_textures_into_materials(mats: list[bpy.types.Material], tex_paths: dict[str, Path]) -> None:
    def load_img(path: Path, cs: str, name: str) -> bpy.types.Image:
        img = bpy.data.images.load(str(path), check_existing=False)
        img.name = name
        if EXPORT_TEX_RES != BAKE_RES:
            img.scale(EXPORT_TEX_RES, EXPORT_TEX_RES)
        img.colorspace_settings.name = cs
        img.pack()
        return img

    img_alb = load_img(tex_paths["albedo"], "sRGB", "unit_ozutsu_albedo")
    img_nrm = load_img(tex_paths["normal"], "Non-Color", "unit_ozutsu_normal")
    img_em = load_img(tex_paths["emission"], "sRGB", "unit_ozutsu_emission")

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
        # DO NOT link Alpha -> bsdf Alpha so material remains OPAQUE (alpha holds team-color mask!)

        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = img_nrm
        t_nrm.location = (-440, -120)
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-160, -120)
        nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

        bsdf.inputs["Roughness"].default_value = float(mat.get("export_roughness", 0.45))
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
    wheel_bones = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]

    # Precompute exact local translation vector on Barrel_Recoil for 0.45m backward recoil!
    b_recoil_data = arm.data.bones["Barrel_Recoil"]
    recoil_local_delta = b_recoil_data.matrix_local.to_3x3().inverted() @ (-BARREL_AXIS * 0.45)
    brace_local_delta = b_recoil_data.matrix_local.to_3x3().inverted() @ (BARREL_AXIS * 0.03)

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

    def key_pose(pb_name: str, frame: int, loc=None, rot_q=None) -> None:
        pb = arm.pose.bones[pb_name]
        if loc is not None:
            pb.location = loc
            pb.keyframe_insert(data_path="location", frame=frame)
        if rot_q is not None:
            pb.rotation_quaternion = rot_q
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)

    def world_rot_to_bone(bname: str, world_euler: Euler) -> Quaternion:
        bm = arm.data.bones[bname].matrix_local.to_3x3()
        return (bm.inverted() @ world_euler.to_matrix() @ bm).to_quaternion()

    def world_loc_to_bone(bname: str, world_delta: Vector) -> Vector:
        bm = arm.data.bones[bname].matrix_local.to_3x3()
        return bm.inverted() @ world_delta

    # 1. Idle (2.0s = 80 frames): subtle dragon cannon idle breathe & readiness
    act, slot = new_clip("Idle")
    for f, dz, dp in ((0, 0.0, 0.0), (20, 0.005, 0.006), (40, 0.0, 0.0), (60, -0.004, -0.005), (80, 0.0, 0.0)):
        key_pose("Cannon_Root", f, loc=world_loc_to_bone("Cannon_Root", Vector((0.0, 0.0, dz))), rot_q=world_rot_to_bone("Cannon_Root", Euler((dp, 0.0, 0.0))))
        key_pose("Barrel_Recoil", f, loc=Vector((0.0, 0.0, 0.0)), rot_q=world_rot_to_bone("Barrel_Recoil", Euler((-dp * 1.4, 0.0, 0.0))))
    push_nla("Idle", act, slot)

    # 2. Walk (1.2s = 48 frames): wheels spin 1 full revolution (2*pi) forward, gentle carriage cadence
    act, slot = new_clip("Walk")
    steps = 12
    for si in range(steps + 1):
        t = si / steps
        f = int(round(t * 48))
        ang = t * math.tau
        bob_z = 0.012 * abs(math.sin(ang * 2.0))
        pitch = 0.018 * math.sin(ang * 2.0)
        roll = 0.010 * math.sin(ang)
        key_pose("Cannon_Root", f, loc=world_loc_to_bone("Cannon_Root", Vector((0.0, 0.0, bob_z))), rot_q=world_rot_to_bone("Cannon_Root", Euler((pitch, roll, 0.0))))
        # Wheel bone tail is along +X, so rotating around bone local +Y (which aligns with +X!) spins forward!
        for wb in wheel_bones:
            # Negative X Euler tilts forward (-Y) downward, i.e., rolling toward -Y (Godot +Z)!
            key_pose(wb, f, rot_q=world_rot_to_bone(wb, Euler((ang, 0.0, 0.0))))
    push_nla("Walk", act, slot)

    # 3. Run (0.7s = 28 frames): faster full revolution + brisk suspension rock
    act, slot = new_clip("Run")
    steps = 10
    for si in range(steps + 1):
        t = si / steps
        f = int(round(t * 28))
        ang = t * math.tau
        bob_z = 0.022 * abs(math.sin(ang * 2.0))
        pitch = 0.030 * math.sin(ang * 2.0)
        key_pose("Cannon_Root", f, loc=world_loc_to_bone("Cannon_Root", Vector((0.0, 0.0, bob_z))), rot_q=world_rot_to_bone("Cannon_Root", Euler((pitch, 0.0, 0.0))))
        for wb in wheel_bones:
            key_pose(wb, f, rot_q=world_rot_to_bone(wb, Euler((ang, 0.0, 0.0))))
    push_nla("Run", act, slot)

    # 4. Attack (1.0s = 40 frames): crisp 0.45m barrel kickback recoil + gentle carriage tilt at t=0.25s (f10), smooth recovery by t=1.0s (f40)
    act, slot = new_clip("Attack")
    attack_keys = [
        (0,  Vector((0, 0, 0)),       Vector((0, 0, 0)),          0.0,    0.0),
        (6,  brace_local_delta,       Vector((0, -0.01, -0.005)), +0.015, -0.02),  # t=0.15s brace before blast
        (10, recoil_local_delta,      Vector((0, +0.05, -0.012)), -0.075, +0.14),  # t=0.25s PEAK 0.45m recoil + carriage tilt!
        (18, recoil_local_delta * 0.55, Vector((0, +0.025, 0.0)), -0.035, +0.07),  # t=0.45s spring return
        (28, recoil_local_delta * 0.14, Vector((0, +0.005, 0.0)), -0.008, +0.02),  # t=0.70s settle
        (40, Vector((0, 0, 0)),       Vector((0, 0, 0)),          0.0,    0.0),    # t=1.00s clean rest
    ]
    for f, b_loc, c_world_loc, c_pitch, w_kick in attack_keys:
        key_pose("Barrel_Recoil", f, loc=b_loc, rot_q=Quaternion((1.0, 0.0, 0.0, 0.0)))
        key_pose("Cannon_Root", f, loc=world_loc_to_bone("Cannon_Root", c_world_loc), rot_q=world_rot_to_bone("Cannon_Root", Euler((c_pitch, 0.0, 0.0))))
        for wb in wheel_bones:
            key_pose(wb, f, rot_q=world_rot_to_bone(wb, Euler((w_kick, 0.0, 0.0))))
    push_nla("Attack", act, slot)

    # 5. Death (1.2s = 48 frames): wheel collapse outward + carriage & barrel drop cleanly ONTO ground y=0!
    act, slot = new_clip("Death")
    death_keys = [
        (0,  Vector((0, 0, 0)),          0.0,   0.0,   0.0,  0.0),
        (12, Vector((0, 0.02, -0.04)),   0.04,  0.04,  0.14, 0.45),
        (28, Vector((0, 0.04, -0.09)),   0.09,  0.08,  0.26, 1.05),
        (48, Vector((0, 0.05, -0.10)),   0.10,  0.10,  0.28, 1.22),
    ]
    for f, c_loc, c_pitch, c_roll, b_drop_pitch, w_splay in death_keys:
        # Note: +X Euler tilts -Y (forward barrel/muzzle) DOWNWARD toward ground Z=0!
        key_pose("Cannon_Root", f, loc=world_loc_to_bone("Cannon_Root", c_loc), rot_q=world_rot_to_bone("Cannon_Root", Euler((+c_pitch, c_roll, 0.0))))
        key_pose("Barrel_Recoil", f, loc=Vector((0.0, 0.0, 0.0)), rot_q=world_rot_to_bone("Barrel_Recoil", Euler((+b_drop_pitch, 0.0, 0.0))))
        key_pose("Wheel_FL", f, loc=world_loc_to_bone("Wheel_FL", Vector((-0.08 * (w_splay / 1.22), 0.0, -0.14 * (w_splay / 1.22)))), rot_q=world_rot_to_bone("Wheel_FL", Euler((0.25 * w_splay, -w_splay, 0.0))))
        key_pose("Wheel_FR", f, loc=world_loc_to_bone("Wheel_FR", Vector((+0.08 * (w_splay / 1.22), 0.0, -0.14 * (w_splay / 1.22)))), rot_q=world_rot_to_bone("Wheel_FR", Euler((0.25 * w_splay, +w_splay, 0.0))))
        key_pose("Wheel_RL", f, loc=world_loc_to_bone("Wheel_RL", Vector((-0.08 * (w_splay / 1.22), 0.0, -0.18 * (w_splay / 1.22)))), rot_q=world_rot_to_bone("Wheel_RL", Euler((-0.30 * w_splay, -w_splay * 0.95, 0.0))))
        key_pose("Wheel_RR", f, loc=world_loc_to_bone("Wheel_RR", Vector((+0.08 * (w_splay / 1.22), 0.0, -0.18 * (w_splay / 1.22)))), rot_q=world_rot_to_bone("Wheel_RR", Euler((-0.30 * w_splay, +w_splay * 0.95, 0.0))))
    push_nla("Death", act, slot)

    # Reset pose to Rest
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
    hull = build_cannon_hull(arm, mats)
    wheels = [
        build_wheel_mesh("OzutsuWheel_FL", "Wheel_FL", arm, mats),
        build_wheel_mesh("OzutsuWheel_FR", "Wheel_FR", arm, mats),
        build_wheel_mesh("OzutsuWheel_RL", "Wheel_RL", arm, mats),
        build_wheel_mesh("OzutsuWheel_RR", "Wheel_RR", arm, mats),
    ]
    all_meshes = [hull] + wheels

    total_tris = sum(sum(max(1, len(p.vertices) - 2) for p in m.data.polygons) for m in all_meshes)
    print(f"[Ozutsu] Built sculpted mesh: {total_tris:,} tris across {len(all_meshes)} meshes", flush=True)

    tex_paths = unwrap_and_bake(all_meshes)
    wire_baked_textures_into_materials(mats, tex_paths)
    build_animations(arm)

    # Purge unused datablocks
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
    print(f"[Ozutsu] Exported {OUT_GLB} ({sz:.2f} MB) in {time.perf_counter() - t_start:.1f}s", flush=True)


if __name__ == "__main__":
    main()
