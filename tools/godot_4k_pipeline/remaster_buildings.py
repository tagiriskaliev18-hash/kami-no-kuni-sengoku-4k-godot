"""
Stage 3A: Blender 5.3 AAA 4K/2K Remaster of all 22 Japanese Buildings & Era Modules
for Kami no Kuni: Sengoku Legends 4K (Godot 4.7+).

Features:
  - Atomic OptiX GPU lockfile (tools/godot_4k_pipeline/.optix_gpu.lock) wrapping ONLY
    the Cycles GPU bake step so sibling Blender workers run CPU work 100% in parallel
    with zero RTX 4060 8 GB VRAM contention.
  - Bespoke Japanese Sengoku architectural 3D sculpting:
      * Automatic mesh-conforming 3D kawara barrel tiles, mune ridges, onigawara & eave medallions
      * Volumetric interlocking ishigaki cornerstones (sangi-zumi quoins)
      * Carved masugumi roof eave brackets & veranda timber beams
      * High-detail gilded shachihoko dragon-carp roof finials
      * Museum-grade high-poly Komainu lion-dogs (20k+ tris combined on TC & Shrine!)
        with spiral karajishi mane coils, carved lotus plinths, fangs & flame-tails
      * Glowing shoji castle windows, chochin paper lanterns, forge/tatara hearths,
        celestial hero altar spirit runes & volcanic demon hellfire braziers
      * Waving 3D clan nobori banners & noren curtains with exact 0 A.D. team-color
        alpha masking (alpha=0.0 -> clan tint, alpha=1.0 -> stone/wood/roof/plaster)
  - Strict GateDoor_L / GateDoor_R hinge-pivot preservation on bldg_jp_gate:
      Empty pivot nodes GateDoor_L @ (-1.55, 0, 0) & GateDoor_R @ (1.55, 0, 0)
      parenting GateDoor_L_LOD0..3 & GateDoor_R_LOD0..3 so rotation.y = +-1.32 swings cleanly!
  - Edge-creased architectural Catmull-Clark Subdivision + 3D material-aware relief displacement
  - All 5 Cycles OptiX baked PNG maps (albedo RGBA w/ team alpha, normal OpenGL +Y,
    orm AO/Rough/Metal, comic_mask Cavity/Ink/Hatch/SSS, emission RGB)
  - 4-Tier LODs (_LOD0, _LOD1 ~42%, _LOD2 ~15%, _LOD3 ~3.5%) exported to
    godot_remaster/assets/raw_glb/buildings/

Usage:
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_buildings.py
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_buildings.py -- --only bldg_jp_castle
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_buildings.py -- --only bldg_jp_gate,bldg_jp_tc
  blender --factory-startup --background --python tools/godot_4k_pipeline/remaster_buildings.py -- --skip-existing
"""

from __future__ import annotations

import contextlib
import math
import os
import sys
import time
from pathlib import Path
from typing import Iterator

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import (
    OUT_GLB_ROOT,
    OUT_TEX_ROOT,
    SRC_MODELS_DIR,
    SculptAdder,
    _ensure_mat_slot,
    _image_to_numpy,
    _linear_to_srgb,
    _make_bake_proxy,
    _perp_frame,
    _save_numpy_png,
    _set_bake_target_image,
    build_aaa_export_material,
    ensure_material,
    export_aaa_glb,
    get_mesh_tri_count,
    import_reference_glb,
    preserve_source_uvs_and_wire_materials,
    set_active_and_select,
    setup_cycles_optix,
)

LOCK_PATH = SCRIPT_DIR / ".optix_gpu.lock"
LOCK_STALE_SECONDS = 300.0
OUT_BLDG_DIR = OUT_GLB_ROOT / "buildings"

# ---------------------------------------------------------------------------
# 22 Active Japanese Building & Era Module Specifications
# ---------------------------------------------------------------------------
ASSET_SPECS: dict[str, dict] = {
    # --- 7 Major 4K Landmarks (4096x4096; LOD0 = 45,000..88,000 tris) ---
    "bldg_jp_castle": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 72000,
        "max_tris": 88000,
        "disp": 0.0028,
        "kawara_max": 340,
        "has_team_color": True,
    },
    "bldg_jp_tc": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 65000,
        "max_tris": 80000,
        "disp": 0.0026,
        "kawara_max": 300,
        "has_team_color": True,
    },
    "bldg_jp_shrine": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 60000,
        "max_tris": 75000,
        "disp": 0.0025,
        "kawara_max": 260,
        "has_team_color": True,
    },
    "bldg_jp_dojo": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 48000,
        "max_tris": 62000,
        "disp": 0.0026,
        "kawara_max": 260,
        "has_team_color": True,
    },
    "bldg_jp_hero_altar": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 46000,
        "max_tris": 60000,
        "disp": 0.0030,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_demon_barracks": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 50000,
        "max_tris": 65000,
        "disp": 0.0034,
        "kawara_max": 220,
        "has_team_color": True,
    },
    "bldg_jp_gate": {
        "tier": "landmark",
        "tex_size": 4096,
        "min_tris": 46000,
        "max_tris": 60000,
        "disp": 0.0024,
        "kawara_max": 220,
        "has_team_color": True,
    },
    # --- 15 Secondary Buildings & Era Modules (2048x2048) ---
    "bldg_jp_house": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0026,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_archery": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0025,
        "kawara_max": 200,
        "has_team_color": True,
    },
    "bldg_jp_stable": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0026,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_forge": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0026,
        "kawara_max": 200,
        "has_team_color": True,
    },
    "bldg_jp_market": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0024,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_mill": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0026,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_lumber": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0026,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_mining": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0028,
        "kawara_max": 180,
        "has_team_color": True,
    },
    "bldg_jp_tower": {
        "tier": "secondary",
        "tex_size": 2048,
        "min_tris": 30000,
        "max_tris": 48000,
        "disp": 0.0026,
        "kawara_max": 160,
        "has_team_color": True,
    },
    "bldg_jp_farm": {
        "tier": "module",
        "tex_size": 2048,
        "min_tris": 18000,
        "max_tris": 35000,
        "disp": 0.0030,
        "kawara_max": 0,
        "has_team_color": False,
    },
    "bldg_jp_wall": {
        "tier": "module",
        "tex_size": 2048,
        "min_tris": 18000,
        "max_tris": 35000,
        "disp": 0.0028,
        "kawara_max": 160,
        "has_team_color": True,
    },
    "era3_pagoda_tier": {
        "tier": "module",
        "tex_size": 2048,
        "min_tris": 18000,
        "max_tris": 35000,
        "disp": 0.0020,
        "kawara_max": 160,
        "has_team_color": False,
    },
    "era4_tenshu_crown": {
        "tier": "module",
        "tex_size": 2048,
        "min_tris": 20000,
        "max_tris": 35000,
        "disp": 0.0020,
        "kawara_max": 180,
        "has_team_color": False,
    },
    "era_forge_tatara": {
        "tier": "module",
        "tex_size": 2048,
        "min_tris": 18000,
        "max_tris": 35000,
        "disp": 0.0028,
        "kawara_max": 80,
        "has_team_color": False,
    },
    "bldg_scaffolding": {
        "tier": "module",
        "tex_size": 2048,
        "min_tris": 18000,
        "max_tris": 35000,
        "disp": 0.0018,
        "kawara_max": 0,
        "has_team_color": True,
    },
}

ASSET_ORDER = list(ASSET_SPECS.keys())


# ---------------------------------------------------------------------------
# 1. Atomic OptiX GPU Lockfile (RTX 4060 8 GB Multi-Worker Safety)
# ---------------------------------------------------------------------------
@contextlib.contextmanager
def optix_gpu_lock(asset_name: str) -> Iterator[None]:
    """
    Acquire tools/godot_4k_pipeline/.optix_gpu.lock using atomic os.O_CREAT | os.O_EXCL
    with 300s stale lock recovery so only one Blender worker uses OptiX GPU VRAM at a time.
    """
    LOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
    waited = 0.0
    fd = None
    while True:
        try:
            fd = os.open(str(LOCK_PATH), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            payload = f"pid={os.getpid()} asset={asset_name} time={time.time():.2f}\n".encode("utf-8")
            os.write(fd, payload)
            os.close(fd)
            fd = None
            if waited > 0.5:
                print(f"[GPU Lock] Acquired OptiX lock for {asset_name} after waiting {waited:.1f}s", flush=True)
            break
        except FileExistsError:
            try:
                st = LOCK_PATH.stat()
                age = time.time() - st.st_mtime
                if age > LOCK_STALE_SECONDS:
                    print(f"[GPU Lock] Breaking stale lock ({age:.0f}s old) for {asset_name}", flush=True)
                    try:
                        LOCK_PATH.unlink()
                    except FileNotFoundError:
                        pass
                    continue
            except FileNotFoundError:
                continue
            if waited == 0.0:
                print(f"[GPU Lock] Waiting for sibling worker to finish OptiX bake ({asset_name})...", flush=True)
            time.sleep(1.5)
            waited += 1.5
    try:
        yield
    finally:
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass
        try:
            LOCK_PATH.unlink()
        except FileNotFoundError:
            pass


# ---------------------------------------------------------------------------
# 2. AAA Architectural Material Library
# ---------------------------------------------------------------------------
ARCH_MAT_DEFS: dict[str, dict] = {
    "AAA_KawaraTile": dict(base_color=(0.14, 0.16, 0.20), roughness=0.44, metallic=0.14),
    "AAA_KawaraRidge": dict(base_color=(0.10, 0.11, 0.15), roughness=0.38, metallic=0.22),
    "AAA_ObsidianKawara": dict(base_color=(0.07, 0.06, 0.09), roughness=0.30, metallic=0.32),
    "AAA_IshigakiStone": dict(base_color=(0.34, 0.33, 0.30), roughness=0.84, metallic=0.02),
    "AAA_CarvedGranite": dict(base_color=(0.44, 0.43, 0.40), roughness=0.78, metallic=0.03),
    "AAA_MossyGranite": dict(base_color=(0.24, 0.32, 0.20), roughness=0.86, metallic=0.01),
    "AAA_ShikkuiPlaster": dict(base_color=(0.86, 0.83, 0.76), roughness=0.82, metallic=0.0),
    "AAA_DarkCedar": dict(base_color=(0.19, 0.12, 0.08), roughness=0.68, metallic=0.02),
    "AAA_WarmTimber": dict(base_color=(0.36, 0.22, 0.12), roughness=0.64, metallic=0.02),
    "AAA_VermilionLacquer": dict(base_color=(0.68, 0.11, 0.07), roughness=0.28, metallic=0.08),
    "AAA_BlackLacquer": dict(base_color=(0.05, 0.04, 0.05), roughness=0.22, metallic=0.15),
    "AAA_BurnishedGold": dict(base_color=(0.88, 0.68, 0.20), roughness=0.24, metallic=0.92),
    "AAA_ForgedIron": dict(base_color=(0.14, 0.14, 0.16), roughness=0.42, metallic=0.86),
    "AAA_TamahaganeSteel": dict(base_color=(0.74, 0.77, 0.82), roughness=0.16, metallic=0.96),
    "AAA_BronzeGold": dict(base_color=(0.62, 0.46, 0.18), roughness=0.32, metallic=0.84),
    "AAA_Bamboo": dict(base_color=(0.48, 0.50, 0.24), roughness=0.50, metallic=0.02),
    "AAA_HempRope": dict(base_color=(0.60, 0.49, 0.31), roughness=0.88, metallic=0.0),
    "AAA_StrawThatch": dict(base_color=(0.56, 0.46, 0.24), roughness=0.90, metallic=0.0),
    "AAA_RiceStalk": dict(base_color=(0.28, 0.52, 0.16), roughness=0.62, metallic=0.0),
    "AAA_RiceGoldGrain": dict(base_color=(0.74, 0.62, 0.22), roughness=0.58, metallic=0.0),
    "AAA_IronOre": dict(base_color=(0.24, 0.25, 0.30), roughness=0.38, metallic=0.78),
    "AAA_GoldOre": dict(base_color=(0.85, 0.66, 0.18), roughness=0.28, metallic=0.90),
    "AAA_OniIvory": dict(base_color=(0.82, 0.76, 0.62), roughness=0.42, metallic=0.04),
    "AAA_ShidePaper": dict(base_color=(0.94, 0.92, 0.87), roughness=0.74, metallic=0.0),
    # Team-colored cloth materials (baked with alpha = 0.0 in albedo.png!)
    "AAA_ClanBanner": dict(base_color=(0.88, 0.86, 0.82), roughness=0.72, metallic=0.02),
    "AAA_TeamNoren": dict(base_color=(0.85, 0.83, 0.79), roughness=0.76, metallic=0.0),
    "AAA_TeamTrim": dict(base_color=(0.84, 0.82, 0.78), roughness=0.55, metallic=0.06),
    # Emissive glow materials (bright in emission.png!)
    "AAA_WarmWindowGlow": dict(
        base_color=(1.0, 0.80, 0.42), roughness=0.35, metallic=0.0,
        emission=(1.0, 0.66, 0.22), emission_strength=2.2,
    ),
    "AAA_ChochinPaperGlow": dict(
        base_color=(1.0, 0.84, 0.50), roughness=0.45, metallic=0.0,
        emission=(1.0, 0.58, 0.18), emission_strength=2.3,
    ),
    "AAA_ForgeEmberGlow": dict(
        base_color=(1.0, 0.46, 0.08), roughness=0.40, metallic=0.0,
        emission=(1.0, 0.36, 0.04), emission_strength=2.5,
    ),
    "AAA_SpiritRuneGlow": dict(
        base_color=(0.55, 0.92, 1.0), roughness=0.22, metallic=0.10,
        emission=(0.35, 0.84, 1.0), emission_strength=2.4,
    ),
    "AAA_SpiritGoldGlow": dict(
        base_color=(1.0, 0.88, 0.42), roughness=0.24, metallic=0.35,
        emission=(1.0, 0.76, 0.24), emission_strength=2.3,
    ),
    "AAA_HellfireGlow": dict(
        base_color=(1.0, 0.24, 0.06), roughness=0.35, metallic=0.0,
        emission=(1.0, 0.18, 0.03), emission_strength=2.6,
    ),
    "AAA_DemonRuneGlow": dict(
        base_color=(0.95, 0.14, 0.28), roughness=0.28, metallic=0.05,
        emission=(0.98, 0.12, 0.32), emission_strength=2.4,
    ),
}


def get_arch_mat(name: str) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    spec = ARCH_MAT_DEFS.get(name, dict(base_color=(0.5, 0.5, 0.5), roughness=0.6, metallic=0.0))
    return ensure_material(name, **spec)


# ---------------------------------------------------------------------------
# 3. Architectural BMesh Sculptor
# ---------------------------------------------------------------------------
class ArchSculptor(SculptAdder):
    """
    High-poly architectural bmesh builder operating in world-consistent coordinates
    (automatically transformed into target mesh local space) with clean UVs & materials.
    """

    def __init__(self, target_mesh: bpy.types.Object, world_space: bool = True):
        super().__init__(target_mesh)
        self.world_space = world_space
        self.inv_mw = target_mesh.matrix_world.inverted() if world_space else Matrix.Identity(4)

    def _pt(self, p: Vector) -> Vector:
        return self.inv_mw @ p if self.world_space else p

    def _dir(self, d: Vector) -> Vector:
        if not self.world_space:
            return d.normalized()
        out = self.inv_mw.to_3x3() @ d
        return out.normalized() if out.length > 1e-6 else Vector((0.0, 0.0, 1.0))

    def _mat_idx_arch(self, mat_name: str) -> int:
        mat = get_arch_mat(mat_name)
        return _ensure_mat_slot(self.target, mat)

    def add_beveled_box(
        self,
        center: Vector,
        size: tuple[float, float, float],
        mat_name: str,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
        bevel: float = 0.02,
        taper_top: float = 1.0,
    ) -> None:
        """Create a crisp architectural block/beam/quoin with optional top batter taper & chamfer."""
        mat_i = self._mat_idx_arch(mat_name)
        sx, sy, sz = size
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        xf = Matrix.Translation(center) @ rot_m
        if self.world_space:
            xf = self.inv_mw @ xf

        pts = [
            Vector((-hx, -hy, -hz)),
            Vector((hx, -hy, -hz)),
            Vector((hx, hy, -hz)),
            Vector((-hx, hy, -hz)),
            Vector((-hx * taper_top, -hy * taper_top, hz)),
            Vector((hx * taper_top, -hy * taper_top, hz)),
            Vector((hx * taper_top, hy * taper_top, hz)),
            Vector((-hx * taper_top, hy * taper_top, hz)),
        ]
        vs = [self.bm.verts.new(xf @ p) for p in pts]
        self.added_verts += 8
        face_defs = [
            (0, 3, 2, 1),
            (4, 5, 6, 7),
            (0, 1, 5, 4),
            (1, 2, 6, 5),
            (2, 3, 7, 6),
            (3, 0, 4, 7),
        ]
        created_faces = []
        created_edges = set()
        for fidx in face_defs:
            try:
                f = self.bm.faces.new([vs[k] for k in fidx])
                f.material_index = mat_i
                f.smooth = False
                for lp, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                    lp[self.uv_layer].uv = uv
                created_faces.append(f)
                for e in f.edges:
                    created_edges.add(e)
            except ValueError:
                pass
        if bevel > 1e-4 and created_edges:
            bw = min(bevel, min(sx, sy, sz) * 0.24)
            ret = bmesh.ops.bevel(
                self.bm,
                geom=list(created_edges),
                offset=bw,
                segments=1,
                affect="EDGES",
                clamp_overlap=True,
            )
            for f in ret.get("faces", []):
                f.material_index = mat_i
                f.smooth = True

    def add_arch_tube(
        self,
        points: list[Vector],
        radii: list[float],
        mat_name: str,
        sides: int = 8,
        flatten: float = 1.0,
        cap_start: bool = True,
        cap_end: bool = True,
        ridge_amp: float = 0.0,
        ridge_freq: float = 0.0,
        twist: float = 0.0,
    ) -> None:
        get_arch_mat(mat_name)
        pts_l = [self._pt(p) for p in points]
        scale_f = self.inv_mw.to_scale().length / math.sqrt(3.0) if self.world_space else 1.0
        rads_l = [r * scale_f for r in radii]
        self.add_tube(
            pts_l, rads_l, mat_name, [{}] * len(pts_l),
            sides=sides, flatten=flatten, cap_start=cap_start, cap_end=cap_end,
            ridge_amp=ridge_amp, ridge_freq=ridge_freq, twist=twist,
        )

    def add_arch_ribbon(
        self,
        centers: list[Vector],
        widths: list[float],
        thickness: float,
        side_dirs: list[Vector],
        mat_name: str,
        width_segs: int = 4,
        wave_amp: float = 0.0,
    ) -> None:
        get_arch_mat(mat_name)
        c_l = [self._pt(p) for p in centers]
        s_l = [self._dir(d) for d in side_dirs]
        self.add_ribbon(
            c_l, widths, thickness, s_l, mat_name, [{}] * len(c_l),
            width_segs=width_segs, wave_amp=wave_amp,
        )

    def add_arch_orb(
        self, center: Vector, radius: float, mat_name: str, segs: int = 12, rings: int = 8, fluting: float = 0.0
    ) -> None:
        get_arch_mat(mat_name)
        self.add_faceted_orb(self._pt(center), radius, mat_name, {}, segs=segs, rings=rings, fluting=fluting)

    def add_arch_torus(
        self,
        center: Vector,
        axis: Vector,
        major_r: float,
        minor_r: float,
        mat_name: str,
        major_segs: int = 24,
        minor_segs: int = 8,
        wave_amp: float = 0.0,
        wave_freq: int = 8,
    ) -> None:
        get_arch_mat(mat_name)
        self.add_torus_ring(
            self._pt(center), self._dir(axis), major_r, minor_r, mat_name, {},
            major_segs=major_segs, minor_segs=minor_segs, wave_amp=wave_amp, wave_freq=wave_freq,
        )

    def add_cylinder(
        self,
        p0: Vector,
        p1: Vector,
        r0: float,
        r1: float,
        mat_name: str,
        sides: int = 10,
        segs: int = 2,
        ridge_amp: float = 0.0,
        ridge_freq: float = 0.0,
    ) -> None:
        pts = [p0.lerp(p1, i / max(1, segs)) for i in range(segs + 1)]
        rads = [r0 + (r1 - r0) * (i / max(1, segs)) for i in range(segs + 1)]
        self.add_arch_tube(pts, rads, mat_name, sides=sides, ridge_amp=ridge_amp, ridge_freq=ridge_freq)

    def add_kawara_roof_system(
        self,
        source_meshes: list[bpy.types.Object],
        max_tiles: int = 240,
        tile_radius: float = 0.055,
        tile_mat: str = "AAA_KawaraTile",
        ridge_mat: str = "AAA_KawaraRidge",
        eave_gold_medallions: bool = False,
        min_z: float = 1.0,
    ) -> int:
        """
        Inspect real sloped roof polygons on source_meshes and lay 3D semicircular
        marugawara barrel tiles + mune ridge beams + nokimarugawara circular eave
        medallions conforming tightly to the building's actual roof planes!
        """
        if max_tiles <= 0:
            return 0
        # Collect candidate roof faces (sloped upward surfaces above min_z)
        candidates: list[tuple[float, Vector, Vector, Vector, float, float]] = []
        ridge_edges: list[tuple[float, Vector, Vector]] = []

        for obj in source_meshes:
            me = obj.data
            mw = obj.matrix_world
            mw3 = mw.to_3x3().normalized()
            verts = me.vertices
            # Build temporary face normal cache
            face_info: dict[int, tuple[Vector, Vector, float]] = {}
            for poly in me.polygons:
                wn = (mw3 @ poly.normal).normalized()
                wc = mw @ poly.center
                if 0.28 < wn.z < 0.93 and wc.z > min_z and poly.area > 0.04:
                    # Steepest descent slope direction along roof plane
                    down = Vector((0.0, 0.0, -1.0))
                    slope = down - wn * down.dot(wn)
                    if slope.length < 0.15:
                        continue
                    slope.normalize()
                    horiz = wn.cross(slope).normalized()
                    # Measure face extent along slope & across slope
                    wpts = [mw @ verts[vi].co for vi in poly.vertices]
                    s_vals = [(p - wc).dot(slope) for p in wpts]
                    h_vals = [(p - wc).dot(horiz) for p in wpts]
                    s_span = max(s_vals) - min(s_vals)
                    h_span = max(h_vals) - min(h_vals)
                    if s_span > 0.18 and h_span > 0.14:
                        candidates.append((poly.area, wc, wn, slope, s_span, h_span))
                        face_info[poly.index] = (wc, wn, poly.area)

            # Detect horizontal roof ridge edges (shared by two oppositely-sloping roof faces!)
            edge_to_faces: dict[tuple[int, int], list[int]] = {}
            for pi in face_info:
                poly = me.polygons[pi]
                for ek in poly.edge_keys:
                    edge_to_faces.setdefault(ek, []).append(pi)
            for (v0, v1), pis in edge_to_faces.items():
                p0 = mw @ verts[v0].co
                p1 = mw @ verts[v1].co
                elen = (p1 - p0).length
                if elen < 0.25:
                    continue
                if len(pis) == 2:
                    n0 = face_info[pis[0]][1]
                    n1 = face_info[pis[1]][1]
                    # Ridge if faces diverge across edge (dot < 0.55) and edge is near top
                    if n0.dot(n1) < 0.55 and abs(p1.z - p0.z) < elen * 0.65:
                        ridge_edges.append((elen, p0, p1))

        # Sort roof faces by area so largest visible roof slopes get crisp 3D kawara ribs
        candidates.sort(key=lambda item: item[0], reverse=True)
        placed_tiles = 0
        used_cells: set[tuple[int, int, int]] = set()
        cell_sz = max(tile_radius * 3.8, 0.22)

        for area, wc, wn, slope, s_span, h_span in candidates:
            if placed_tiles >= max_tiles:
                break
            horiz = wn.cross(slope).normalized()
            n_cols = max(1, min(6, int(h_span / max(tile_radius * 4.4, 0.26))))
            for ci in range(n_cols):
                if placed_tiles >= max_tiles:
                    break
                frac = (ci + 0.5) / n_cols - 0.5
                center_line = wc + horiz * (frac * h_span * 0.84) + wn * (tile_radius * 0.52)
                key = (int(round(center_line.x / cell_sz)), int(round(center_line.y / cell_sz)), int(round(center_line.z / cell_sz)))
                if key in used_cells:
                    continue
                used_cells.add(key)

                half_s = min(s_span * 0.46, 1.35)
                p_top = center_line - slope * half_s
                p_mid = center_line + wn * (tile_radius * 0.14)
                p_bot = center_line + slope * half_s
                self.add_arch_tube(
                    [p_top, p_mid, p_bot],
                    [tile_radius * 0.88, tile_radius, tile_radius * 1.05],
                    tile_mat,
                    sides=6,
                    flatten=0.68,
                    cap_start=True,
                    cap_end=True,
                )
                # Circular stamped nokimarugawara medallion at lower eave end!
                med_mat = "AAA_BurnishedGold" if (eave_gold_medallions and (placed_tiles % 3 == 0)) else ridge_mat
                self.add_arch_tube(
                    [p_bot - slope * (tile_radius * 0.35), p_bot + slope * (tile_radius * 0.55)],
                    [tile_radius * 1.18, tile_radius * 1.12],
                    med_mat,
                    sides=6,
                    flatten=0.85,
                )
                placed_tiles += 1

        # Sculpt heavy 3D mune ridge beams + upturned onigawara ridge end-caps
        ridge_edges.sort(key=lambda item: item[0], reverse=True)
        ridge_used: set[tuple[int, int, int]] = set()
        for elen, p0, p1 in ridge_edges[:55]:
            mid = (p0 + p1) * 0.5
            rkey = (int(round(mid.x / 0.35)), int(round(mid.y / 0.35)), int(round(mid.z / 0.35)))
            if rkey in ridge_used:
                continue
            ridge_used.add(rkey)
            r_rad = tile_radius * 1.55
            lift = Vector((0.0, 0.0, r_rad * 0.72))
            self.add_arch_tube(
                [p0 + lift, mid + lift * 1.08, p1 + lift],
                [r_rad * 1.15, r_rad, r_rad * 1.15],
                ridge_mat,
                sides=6,
                flatten=0.85,
            )
            # Upturned onigawara ridge-end ornaments on long horizontal main ridges
            if elen > 0.9 and abs(p1.z - p0.z) < 0.15:
                tang = (p1 - p0).normalized()
                for end_pt, sgn in ((p0, -1.0), (p1, 1.0)):
                    o0 = end_pt + lift
                    o1 = o0 + tang * (sgn * r_rad * 1.1) + Vector((0.0, 0.0, r_rad * 1.4))
                    o2 = o1 + tang * (sgn * r_rad * 0.6) + Vector((0.0, 0.0, r_rad * 1.2))
                    self.add_arch_tube(
                        [o0, o1, o2],
                        [r_rad * 1.25, r_rad * 0.92, r_rad * 0.38],
                        "AAA_BurnishedGold" if eave_gold_medallions else ridge_mat,
                        sides=6,
                        flatten=0.65,
                    )

        return placed_tiles

    def add_ishigaki_cornerstones(
        self,
        bbox_min: Vector,
        bbox_max: Vector,
        z_bot: float = 0.0,
        z_top: float = 1.65,
        inset_frac: float = 0.88,
        courses: int = 5,
        mat_name: str = "AAA_IshigakiStone",
    ) -> None:
        """Build interlocking sangi-zumi battered stone corner quoins around building foundation."""
        cx = 0.5 * (bbox_min.x + bbox_max.x)
        cy = 0.5 * (bbox_min.y + bbox_max.y)
        rx = 0.5 * (bbox_max.x - bbox_min.x) * inset_frac
        ry = 0.5 * (bbox_max.y - bbox_min.y) * inset_frac
        dz = (z_top - z_bot) / max(1, courses)

        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                for ci in range(courses):
                    t = (ci + 0.5) / courses
                    batter = 1.0 - 0.11 * t
                    zc = z_bot + (ci + 0.5) * dz
                    # Alternating long/short sangi-zumi interlocking granite blocks!
                    long_x = (ci % 2 == 0)
                    bx = 0.62 if long_x else 0.38
                    by = 0.38 if long_x else 0.62
                    px = cx + sx * (rx * batter - bx * 0.35)
                    py = cy + sy * (ry * batter - by * 0.35)
                    self.add_beveled_box(
                        Vector((px, py, zc)),
                        (bx, by, dz * 0.94),
                        mat_name,
                        rot_euler=(0.0, 0.0, 0.04 * sx * sy * ((-1) ** ci)),
                        bevel=0.04,
                        taper_top=0.95,
                    )

    def add_masugumi_brackets(
        self,
        center_xy: tuple[float, float],
        half_xy: tuple[float, float],
        z_level: float,
        count_per_side: int = 4,
        scale: float = 1.0,
        wood_mat: str = "AAA_DarkCedar",
        accent_mat: str = "AAA_VermilionLacquer",
    ) -> None:
        """Carved Japanese tokyo / masugumi stepped timber eave brackets under roof overhangs."""
        cx, cy = center_xy
        hx, hy = half_xy
        for side_idx in range(4):
            for bi in range(count_per_side):
                u = ((bi + 0.5) / count_per_side - 0.5) * 1.65
                if side_idx == 0:
                    pos = Vector((cx + u * hx, cy - hy, z_level))
                    out = Vector((0.0, -1.0, 0.0))
                    yaw = 0.0
                elif side_idx == 1:
                    pos = Vector((cx + u * hx, cy + hy, z_level))
                    out = Vector((0.0, 1.0, 0.0))
                    yaw = math.pi
                elif side_idx == 2:
                    pos = Vector((cx - hx, cy + u * hy, z_level))
                    out = Vector((-1.0, 0.0, 0.0))
                    yaw = -math.pi * 0.5
                else:
                    pos = Vector((cx + hx, cy + u * hy, z_level))
                    out = Vector((1.0, 0.0, 0.0))
                    yaw = math.pi * 0.5

                # 3 stepped corbel blocks (daito -> hijiki -> makito)
                self.add_beveled_box(
                    pos, (0.20 * scale, 0.22 * scale, 0.14 * scale), wood_mat, (0, 0, yaw), bevel=0.015
                )
                self.add_beveled_box(
                    pos + out * (0.12 * scale) + Vector((0, 0, 0.12 * scale)),
                    (0.36 * scale, 0.18 * scale, 0.11 * scale),
                    accent_mat,
                    (0, 0, yaw),
                    bevel=0.015,
                )
                self.add_beveled_box(
                    pos + out * (0.22 * scale) + Vector((0, 0, 0.22 * scale)),
                    (0.46 * scale, 0.24 * scale, 0.10 * scale),
                    wood_mat,
                    (0, 0, yaw),
                    bevel=0.012,
                )

    def add_shachihoko_finial(
        self, base: Vector, facing_dir: Vector, scale: float = 1.0, mat_name: str = "AAA_BurnishedGold"
    ) -> None:
        """Sculpted museum-grade gilded Shachihoko carp-dragon roof finial with dorsal fins & split tail."""
        fwd = Vector((facing_dir.x, facing_dir.y, 0.0))
        if fwd.length < 1e-5:
            fwd = Vector((1.0, 0.0, 0.0))
        fwd.normalize()
        up = Vector((0.0, 0.0, 1.0))
        side = up.cross(fwd).normalized()

        # Arched carp-dragon body S-curve (head resting on ridge, tail soaring skyward!)
        body_pts = [
            base + fwd * (0.16 * scale) + up * (0.08 * scale),
            base + fwd * (0.04 * scale) + up * (0.18 * scale),
            base - fwd * (0.06 * scale) + up * (0.36 * scale),
            base - fwd * (0.08 * scale) + up * (0.60 * scale),
            base + fwd * (0.02 * scale) + up * (0.82 * scale),
            base + fwd * (0.12 * scale) + up * (0.98 * scale),
        ]
        rads = [0.15 * scale, 0.17 * scale, 0.145 * scale, 0.115 * scale, 0.075 * scale, 0.045 * scale]
        self.add_arch_tube(body_pts, rads, mat_name, sides=10, flatten=0.78, ridge_amp=0.14, ridge_freq=6.0)

        # Split decorative fanned tail fins
        tail_root = body_pts[-1]
        for sgn in (-1.0, 1.0):
            t_pts = [
                tail_root,
                tail_root + fwd * (0.10 * scale) + side * (sgn * 0.12 * scale) + up * (0.14 * scale),
                tail_root + fwd * (0.16 * scale) + side * (sgn * 0.22 * scale) + up * (0.24 * scale),
            ]
            self.add_arch_tube(t_pts, [0.055 * scale, 0.042 * scale, 0.012 * scale], mat_name, sides=6, flatten=0.45)

        # Swept dorsal ridge spikes along outer curve
        for i in range(1, 5):
            p = body_pts[i]
            sp_dir = (-fwd * 0.7 + up * 0.5).normalized()
            self.add_arch_tube(
                [p, p + sp_dir * (0.14 * scale), p + sp_dir * (0.24 * scale) + up * (0.06 * scale)],
                [0.045 * scale, 0.028 * scale, 0.008 * scale],
                mat_name,
                sides=6,
                flatten=0.4,
            )

        # Dragon snout, whiskers & pectoral side fins
        head = body_pts[0]
        self.add_arch_tube(
            [head, head + fwd * (0.15 * scale) + up * (0.06 * scale), head + fwd * (0.24 * scale) + up * (0.12 * scale)],
            [0.12 * scale, 0.08 * scale, 0.035 * scale],
            mat_name,
            sides=8,
            flatten=0.82,
        )
        for sgn in (-1.0, 1.0):
            # Side pectoral fin
            f0 = body_pts[1] + side * (sgn * 0.12 * scale)
            self.add_arch_tube(
                [f0, f0 + side * (sgn * 0.14 * scale) - fwd * (0.08 * scale) + up * (0.08 * scale),
                 f0 + side * (sgn * 0.22 * scale) - fwd * (0.14 * scale) + up * (0.16 * scale)],
                [0.05 * scale, 0.035 * scale, 0.01 * scale],
                mat_name,
                sides=6,
                flatten=0.35,
            )

    def add_chochin_lantern(
        self,
        top_anchor: Vector,
        radius: float = 0.17,
        height: float = 0.36,
        glow_mat: str = "AAA_ChochinPaperGlow",
        rim_mat: str = "AAA_BlackLacquer",
    ) -> None:
        """Detailed ribbed Japanese chochin paper lantern with lacquer end-caps, bail & tassel."""
        # Hanging iron rod
        self.add_cylinder(top_anchor, top_anchor - Vector((0, 0, height * 0.32)), 0.014, 0.014, "AAA_ForgedIron", sides=6, segs=1)
        top_cap = top_anchor - Vector((0, 0, height * 0.32))
        bot_cap = top_cap - Vector((0, 0, height))
        # Top & bottom lacquered wood rims
        self.add_cylinder(top_cap + Vector((0, 0, 0.025)), top_cap - Vector((0, 0, 0.02)), radius * 0.62, radius * 0.68, rim_mat, sides=10, segs=1)
        self.add_cylinder(bot_cap + Vector((0, 0, 0.02)), bot_cap - Vector((0, 0, 0.025)), radius * 0.68, radius * 0.58, rim_mat, sides=10, segs=1)
        # Ribbed glowing paper lantern body
        n_rings = 7
        pts = [top_cap.lerp(bot_cap, i / (n_rings - 1)) for i in range(n_rings)]
        rads = []
        for i in range(n_rings):
            t = i / (n_rings - 1)
            bulge = math.sin(t * math.pi)
            rib = 1.0 + 0.06 * math.sin(t * math.pi * 10.0)
            rads.append(radius * (0.58 + 0.48 * (bulge ** 0.7)) * rib)
        self.add_arch_tube(pts, rads, glow_mat, sides=12)
        # Hanging silk tassel
        self.add_cylinder(bot_cap - Vector((0, 0, 0.02)), bot_cap - Vector((0, 0, height * 0.42)), 0.018, 0.036, "AAA_VermilionLacquer", sides=6, segs=2)

    def add_clan_nobori_banner(
        self,
        ground_pos: Vector,
        height: float = 2.8,
        flag_width: float = 0.62,
        flag_height: float = 1.65,
        facing_yaw: float = 0.0,
        pole_mat: str = "AAA_BlackLacquer",
    ) -> None:
        """
        Authentic Sengoku nobori war banner: lacquered vertical pole + top horizontal bar
        + billowing volumetric silk cloth using AAA_ClanBanner (baked alpha=0.0 team tint!).
        """
        fwd = Vector((math.cos(facing_yaw), math.sin(facing_yaw), 0.0))
        side = Vector((-math.sin(facing_yaw), math.cos(facing_yaw), 0.0))
        up = Vector((0.0, 0.0, 1.0))

        pole_top = ground_pos + up * height
        # Base stone stand
        self.add_beveled_box(ground_pos + up * 0.10, (0.28, 0.28, 0.20), "AAA_CarvedGranite", (0, 0, facing_yaw), bevel=0.03, taper_top=0.82)
        # Vertical pole + gilded spear finial
        self.add_cylinder(ground_pos + up * 0.16, pole_top, 0.038, 0.026, pole_mat, sides=8, segs=2)
        self.add_cylinder(pole_top, pole_top + up * 0.20, 0.042, 0.008, "AAA_BurnishedGold", sides=8, segs=1)
        # Top horizontal crossbar
        bar_start = pole_top - up * 0.10
        bar_end = bar_start + fwd * (flag_width + 0.08)
        self.add_cylinder(bar_start - fwd * 0.04, bar_end, 0.022, 0.018, pole_mat, sides=6, segs=1)

        # Volumetric billowing team-color clan banner cloth (AAA_ClanBanner -> alpha=0.0!)
        n_segs = 9
        centers = []
        widths = []
        s_dirs = []
        for i in range(n_segs):
            t = i / (n_segs - 1)
            z = (height - 0.12) - t * flag_height
            billow = math.sin(t * math.pi * 1.8) * 0.14 * (t ** 0.7)
            drift = fwd * (flag_width * 0.52 + 0.04 * math.sin(t * math.pi))
            centers.append(ground_pos + drift + side * billow + up * z)
            widths.append(flag_width * (1.0 - 0.05 * t))
            s_dirs.append(fwd)
        self.add_arch_ribbon(centers, widths, 0.018, s_dirs, "AAA_ClanBanner", width_segs=4, wave_amp=0.012)

        # Gold cloth loops tying banner to vertical pole
        for li in range(4):
            lz = (height - 0.25) - li * (flag_height * 0.28)
            self.add_arch_torus(ground_pos + up * lz + fwd * 0.03, up, 0.045, 0.010, "AAA_BurnishedGold", major_segs=10, minor_segs=5)

    def add_glowing_window(
        self,
        center: Vector,
        normal_dir: Vector,
        width: float = 0.55,
        height: float = 0.72,
        glow_mat: str = "AAA_WarmWindowGlow",
        frame_mat: str = "AAA_DarkCedar",
    ) -> None:
        """Recessed glowing paper shoji window with crisp kumiko timber lattice mullion grid."""
        n = Vector((normal_dir.x, normal_dir.y, 0.0)).normalized()
        yaw = math.atan2(n.y, n.x) - math.pi * 0.5
        right = Vector((-n.y, n.x, 0.0)).normalized()
        up = Vector((0.0, 0.0, 1.0))

        # Glowing shoji core panel
        self.add_beveled_box(center + n * 0.02, (width, 0.06, height), glow_mat, (0, 0, yaw), bevel=0.005)
        # Outer timber window frame + sill
        ft = 0.055
        self.add_beveled_box(center + n * 0.055 + up * (height * 0.5), (width + ft * 2, 0.09, ft), frame_mat, (0, 0, yaw), bevel=0.008)
        self.add_beveled_box(center + n * 0.065 - up * (height * 0.5), (width + ft * 2.4, 0.12, ft * 1.2), frame_mat, (0, 0, yaw), bevel=0.008)
        for sgn in (-1.0, 1.0):
            self.add_beveled_box(center + n * 0.055 + right * (sgn * width * 0.5), (ft, 0.09, height), frame_mat, (0, 0, yaw), bevel=0.008)
        # Kumiko interior lattice bars
        self.add_beveled_box(center + n * 0.05, (0.025, 0.04, height * 0.96), frame_mat, (0, 0, yaw), bevel=0.003)
        for rz in (-0.18, 0.18):
            self.add_beveled_box(center + n * 0.05 + up * (height * rz), (width * 0.96, 0.04, 0.024), frame_mat, (0, 0, yaw), bevel=0.003)

    def add_stone_brazier(
        self,
        base_pos: Vector,
        scale: float = 1.0,
        stone_mat: str = "AAA_CarvedGranite",
        bowl_mat: str = "AAA_ForgedIron",
        fire_mat: str = "AAA_ForgeEmberGlow",
    ) -> None:
        """Carved pedestal stone & iron brazier with glowing ember dome and sculpted 3D flame tongues."""
        up = Vector((0.0, 0.0, 1.0))
        # Stepped pedestal base + shaft + iron bowl
        self.add_beveled_box(base_pos + up * (0.12 * scale), (0.68 * scale, 0.68 * scale, 0.24 * scale), stone_mat, bevel=0.03, taper_top=0.88)
        self.add_cylinder(base_pos + up * (0.22 * scale), base_pos + up * (0.84 * scale), 0.24 * scale, 0.18 * scale, stone_mat, sides=8, segs=2)
        self.add_cylinder(base_pos + up * (0.80 * scale), base_pos + up * (1.12 * scale), 0.22 * scale, 0.42 * scale, bowl_mat, sides=10, segs=2)
        self.add_arch_torus(base_pos + up * (1.12 * scale), up, 0.41 * scale, 0.045 * scale, "AAA_BronzeGold", major_segs=16, minor_segs=6)
        # Glowing ember bed + sculpted licking flame tongues (bright in emission.png!)
        bowl_top = base_pos + up * (1.08 * scale)
        self.add_arch_orb(bowl_top, 0.28 * scale, fire_mat, segs=12, rings=8, fluting=0.14)
        for fi in range(5):
            ang = 2.0 * math.pi * fi / 5.0
            r_off = 0.13 * scale if fi > 0 else 0.0
            fh = (0.48 if fi == 0 else 0.34) * scale
            p0 = bowl_top + Vector((math.cos(ang) * r_off, math.sin(ang) * r_off, 0.02 * scale))
            p1 = p0 + Vector((math.cos(ang + 0.4) * 0.06 * scale, math.sin(ang + 0.4) * 0.06 * scale, fh * 0.52))
            p2 = p0 + Vector((-math.cos(ang) * 0.04 * scale, -math.sin(ang) * 0.04 * scale, fh))
            self.add_arch_tube([p0, p1, p2], [0.10 * scale, 0.06 * scale, 0.012 * scale], fire_mat, sides=6, flatten=0.75)


# ---------------------------------------------------------------------------
# 4. Museum-Grade High-Poly Komainu Guardian Sculptor (20k+ tris combined!)
# ---------------------------------------------------------------------------
def sculpt_komainu_museum_upgrade(komainu_objs: list[bpy.types.Object], is_agyo_first: bool = True) -> None:
    """
    Upgrade both Komainu guardian lion-dog statues (TC & Shrine) with:
      - Multi-tier carved granite lotus pedestal plinths with relief moldings
      - Sculpted curly snail-shell karajishi spiral lion mane tufts around head, neck & shoulders
      - Sculpted brow ridges, flaring jaws, fangs (Agyo), ears, muscular rib/haunch coils
      - Swept plumed flame-tail curls along the back haunches
    Result reaches 20,000-28,000 tris combined after smooth organic subdivision!
    """
    for idx, obj in enumerate(komainu_objs):
        is_agyo = ("agyo" in obj.name.lower()) or (idx == 0 and is_agyo_first)
        sc = ArchSculptor(obj, world_space=False)
        pts = [Vector(c) for c in obj.bound_box]
        mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        sz = mx - mn
        cx = 0.5 * (mn.x + mx.x)
        cy = 0.5 * (mn.y + mx.y)
        sx, sy, h = max(sz.x, 0.35), max(sz.y, 0.45), max(sz.z, 0.80)

        # Find existing granite/moss material if present so Komainu stays cohesive
        granite_mat = next((sl.material.name for sl in obj.material_slots if sl.material and "granite" in sl.material.name.lower()), "AAA_CarvedGranite")
        moss_mat = next((sl.material.name for sl in obj.material_slots if sl.material and "moss" in sl.material.name.lower()), "AAA_MossyGranite")

        # 1) Carved multi-tier granite lotus pedestal plinth (kaerumata moldings)
        base_z = mn.z
        sc.add_beveled_box(Vector((cx, cy, base_z + h * 0.045)), (sx * 1.18, sy * 1.12, h * 0.09), granite_mat, bevel=0.025, taper_top=0.94)
        sc.add_beveled_box(Vector((cx, cy, base_z + h * 0.105)), (sx * 1.04, sy * 1.02, h * 0.05), moss_mat, bevel=0.018, taper_top=0.96)
        # Carved lotus petals around pedestal rim
        n_petals = 12
        for pi in range(n_petals):
            ang = 2.0 * math.pi * pi / n_petals
            px = cx + math.cos(ang) * (sx * 0.54)
            py = cy + math.sin(ang) * (sy * 0.50)
            sc.add_arch_orb(Vector((px, py, base_z + h * 0.085)), sx * 0.085, granite_mat, segs=8, rings=6, fluting=0.16)

        # 2) Curly spiral karajishi lion mane tufts (rahotsu coils layered around neck, cheeks, shoulders, crown)
        head_z = mn.z + h * 0.78
        neck_z = mn.z + h * 0.62
        front_y = mn.y + sy * 0.25  # Komainu faces -Y (toward viewer / front approach)
        back_y = mn.y + sy * 0.68

        # 28 layered spiral mane curls ringing the neck, chest ruff, cheeks & shoulder cape!
        for ring_i, (rz, rad_x, rad_y, n_curls, curl_r) in enumerate([
            (neck_z + h * 0.16, sx * 0.34, sy * 0.26, 10, sx * 0.105),
            (neck_z + h * 0.05, sx * 0.40, sy * 0.31, 12, sx * 0.115),
            (neck_z - h * 0.06, sx * 0.38, sy * 0.28, 10, sx * 0.100),
        ]):
            for ci in range(n_curls):
                ang = (2.0 * math.pi * ci / n_curls) + ring_i * 0.28
                # Leave face opening clear in front (-Y)
                if ring_i == 0 and math.sin(ang) < -0.58:
                    continue
                c0 = Vector((cx + math.cos(ang) * rad_x, front_y + sy * 0.14 + math.sin(ang) * rad_y, rz))
                out = Vector((math.cos(ang), math.sin(ang), -0.35)).normalized()
                tang = Vector((-math.sin(ang), math.cos(ang), 0.25)).normalized()
                # Sculpted 3D spiral curl tube + snail-shell bead core
                c1 = c0 + out * (curl_r * 0.95) + tang * (curl_r * 0.55)
                c2 = c1 + out * (curl_r * 0.45) - tang * (curl_r * 0.65) - Vector((0, 0, curl_r * 0.55))
                c3 = c2 - out * (curl_r * 0.45) + Vector((0, 0, curl_r * 0.28))
                sc.add_arch_tube([c0, c1, c2, c3], [curl_r * 0.68, curl_r * 0.58, curl_r * 0.42, curl_r * 0.22], granite_mat, sides=8, ridge_amp=0.14, ridge_freq=4.0)

        # 3) Swept flamboyant flame-tail plume curls rising along back haunches (+Y)
        tail_base = Vector((cx, back_y + sy * 0.14, mn.z + h * 0.26))
        for ti, side_s in enumerate((-1.0, 0.0, 1.0)):
            tw = side_s * sx * 0.22
            th_mult = 1.0 if side_s == 0.0 else 0.78
            t_pts = [
                tail_base + Vector((tw * 0.3, 0.0, 0.0)),
                tail_base + Vector((tw * 0.75, sy * 0.18, h * 0.18 * th_mult)),
                tail_base + Vector((tw * 1.05, sy * 0.24, h * 0.38 * th_mult)),
                tail_base + Vector((tw * 0.85, sy * 0.12, h * 0.52 * th_mult)),
                tail_base + Vector((tw * 0.55, sy * 0.02, h * 0.46 * th_mult)),
            ]
            t_rads = [sx * 0.11, sx * 0.125, sx * 0.10, sx * 0.068, sx * 0.028]
            sc.add_arch_tube(t_pts, t_rads, granite_mat, sides=8, ridge_amp=0.16, ridge_freq=5.0)
            # Scroll spiral curl at tip of each flame tail plume
            sc.add_arch_orb(t_pts[-1], sx * 0.068, moss_mat if ti == 1 else granite_mat, segs=10, rings=8, fluting=0.20)

        # 4) Sculpted expressive brow ridges, arched ears, fangs (Agyo) & shoulder rosettes
        for sgn in (-1.0, 1.0):
            # Flaring sculpted brow crest
            b0 = Vector((cx + sgn * sx * 0.06, front_y - sy * 0.04, head_z + h * 0.06))
            b1 = Vector((cx + sgn * sx * 0.22, front_y - sy * 0.01, head_z + h * 0.11))
            b2 = Vector((cx + sgn * sx * 0.30, front_y + sy * 0.08, head_z + h * 0.07))
            sc.add_arch_tube([b0, b1, b2], [sx * 0.055, sx * 0.065, sx * 0.035], granite_mat, sides=8)
            # Shoulder spiral whirl rosette
            sh = Vector((cx + sgn * sx * 0.36, front_y + sy * 0.14, mn.z + h * 0.46))
            sc.add_arch_torus(sh, Vector((sgn, 0.0, 0.15)), sx * 0.10, sx * 0.036, granite_mat, major_segs=14, minor_segs=6, wave_amp=0.008, wave_freq=5)
            # Sculpted lion paw claws resting on pedestal
            for ci in (-1, 0, 1):
                p0 = Vector((cx + sgn * sx * 0.24 + ci * sx * 0.06, front_y - sy * 0.02, base_z + h * 0.15))
                p1 = p0 + Vector((ci * sx * 0.015, -sy * 0.09, -h * 0.025))
                sc.add_arch_tube([p0, p1], [sx * 0.036, sx * 0.018], granite_mat, sides=6)
            # Agyo open-mouth fangs!
            if is_agyo:
                f0 = Vector((cx + sgn * sx * 0.11, front_y - sy * 0.10, head_z - h * 0.02))
                f1 = f0 + Vector((0.0, -sy * 0.02, -h * 0.055))
                sc.add_arch_tube([f0, f1], [sx * 0.028, sx * 0.008], "AAA_OniIvory", sides=6)

        sc.commit()


# ---------------------------------------------------------------------------
# 5. Architectural Mesh Preprocessing, Edge-Creased Subdivision & 3D Relief
# ---------------------------------------------------------------------------
def _is_organic_mesh(name: str) -> bool:
    nl = name.lower()
    return any(k in nl for k in ("komainu", "shachihoko", "shimenawa", "horn", "rice", "chochin", "lantern"))


def _arch_disp_profile(mat_name: str) -> tuple[str, float, float]:
    """Return (pattern, frequency, amplitude_mult) for architectural 3D vertex relief."""
    ml = mat_name.lower()
    if any(k in ml for k in ("glow", "fire", "ember", "portal", "window", "water", "rune", "hellfire", "chochin")):
        return ("none", 0.0, 0.0)
    if any(k in ml for k in ("ishigaki", "stone", "granite", "moss", "pedestal", "furnace", "rock", "ore")):
        return ("stone", 16.0, 1.15)
    if any(k in ml for k in ("obsidian",)):
        return ("volcanic", 18.0, 1.20)
    if any(k in ml for k in ("kawara", "roof")):
        return ("kawara", 22.0, 0.65)
    if any(k in ml for k in ("cedar", "timber", "wood", "plank", "bamboo", "shide", "tate")):
        return ("wood", 20.0, 0.55)
    if any(k in ml for k in ("shikkui", "plaster", "wall")):
        return ("plaster", 14.0, 0.42)
    if any(k in ml for k in ("banner", "noren", "cloth", "carpet", "team", "trim", "rope", "shimenawa", "straw", "thatch")):
        return ("fabric", 14.0, 0.65)
    if any(k in ml for k in ("gold", "bronze", "brass", "iron", "steel", "lacquer", "vermilion")):
        return ("metal", 24.0, 0.25)
    # 0 A.D. atlas MainMat / FortMat / TenshuMat -> crisp subtle masonry + timber micro-relief
    return ("stone", 18.0, 0.55)


def preprocess_arch_meshes(meshes: list[bpy.types.Object]) -> None:
    """
    Weld seam doubles, remove degenerate faces, fix normals, convert flat tris to quads,
    and apply sharp architectural edge creases (leaving organic statues/ropes smooth!).
    """
    for m in meshes:
        organic = _is_organic_mesh(m.name)
        bm = bmesh.new()
        bm.from_mesh(m.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=4e-4)
        # Remove zero-area / degenerate faces safely
        bad_faces = [f for f in bm.faces if f.calc_area() < 1e-8]
        if bad_faces:
            bmesh.ops.delete(bm, geom=bad_faces, context="FACES")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.join_triangles(
            bm,
            faces=bm.faces,
            cmp_seam=False,
            cmp_sharp=False,
            cmp_uvs=False,
            cmp_vcols=False,
            cmp_materials=True,
            angle_face_threshold=math.radians(38.0),
            angle_shape_threshold=math.radians(40.0),
        )
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

        if not organic:
            cl = bm.edges.layers.float.get("crease_edge")
            if cl is None:
                cl = bm.edges.layers.float.new("crease_edge")
            for e in bm.edges:
                if e.is_boundary or len(e.link_faces) != 2:
                    e[cl] = 0.94
                else:
                    ang = e.calc_face_angle(0.0)
                    if ang > math.radians(32.0):
                        e[cl] = 0.84
                    elif e.link_faces[0].material_index != e.link_faces[1].material_index:
                        e[cl] = 0.78
                    else:
                        e[cl] = 0.0

        bm.to_mesh(m.data)
        bm.free()
        m.data.validate(verbose=False)
        m.data.update()


def apply_arch_subsurf_and_sculpt(
    meshes: list[bpy.types.Object],
    target_min_tris: int,
    target_max_tris: int,
    disp_strength: float = 0.0026,
    subsurf_overrides: dict[str, int] | None = None,
    protected_meshes: set[str] | None = None,
) -> int:
    """
    Edge-creased Catmull-Clark Subdivision + vectorized 3D architectural relief displacement
    + exact LOD0 budget calibration while protecting hero sub-meshes (Komainu, GateDoor_L/R, Chochin).
    """
    t0 = time.perf_counter()
    overrides = subsurf_overrides or {}
    protected = protected_meshes or set()

    all_pts = [m.matrix_world @ Vector(c) for m in meshes for c in m.bound_box]
    mn = Vector((min(p.x for p in all_pts), min(p.y for p in all_pts), min(p.z for p in all_pts)))
    mx = Vector((max(p.x for p in all_pts), max(p.y for p in all_pts), max(p.z for p in all_pts)))
    bbox_diag = max((mx - mn).length, 1.0)

    for m in meshes:
        set_active_and_select([m], active=m)
        cur_tris = get_mesh_tri_count(m)
        if m.name in overrides:
            lv = overrides[m.name]
        elif cur_tris < 2200:
            lv = 2
        elif cur_tris < 18000:
            lv = 1
        else:
            lv = 1 if cur_tris < 35000 else 0

        if lv > 0:
            sub = m.modifiers.new(name="AAA_ArchSubsurf", type="SUBSURF")
            sub.subdivision_type = "CATMULL_CLARK"
            sub.levels = lv
            sub.render_levels = lv
            sub.use_creases = True
            sub.uv_smooth = "PRESERVE_BOUNDARIES"
            sub.boundary_smooth = "PRESERVE_CORNERS"
            bpy.ops.object.modifier_apply(modifier=sub.name)

        # Smart auto-smooth look: smooth on organic & curved faces, crisp normals via weighted bevels
        me = m.data
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))

    # Boost subdivision on largest eligible mesh if below target_min_tris
    total_tris = sum(get_mesh_tri_count(m) for m in meshes)
    boost_iters = 0
    while total_tris < target_min_tris and boost_iters < 3:
        boost_iters += 1
        cands = [m for m in meshes if m.name not in protected] or meshes
        largest = max(cands, key=get_mesh_tri_count)
        set_active_and_select([largest], active=largest)
        sub = largest.modifiers.new(name="AAA_ArchSubsurf_Boost", type="SUBSURF")
        sub.subdivision_type = "CATMULL_CLARK"
        sub.levels = 1
        sub.render_levels = 1
        sub.use_creases = True
        sub.uv_smooth = "PRESERVE_BOUNDARIES"
        sub.boundary_smooth = "PRESERVE_CORNERS"
        bpy.ops.object.modifier_apply(modifier=sub.name)
        largest.data.polygons.foreach_set("use_smooth", [True] * len(largest.data.polygons))
        total_tris = sum(get_mesh_tri_count(m) for m in meshes)
        if total_tris > target_max_tris * 4:
            break

    # Vectorized 3D architectural relief displacement per material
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

        v_mat = np.zeros(n_verts, dtype=np.int32)
        for poly in me.polygons:
            mi = poly.material_index
            for vi in poly.vertices:
                v_mat[vi] = mi

        # Scale-consistent normalized coordinates
        scale_inv = 1.0 / max(bbox_diag, 1.0)
        p = coords * scale_inv
        disp = np.zeros(n_verts, dtype=np.float32)

        for mi, slot in enumerate(m.material_slots):
            mname = slot.material.name if slot.material else ""
            pat, freq, amult = _arch_disp_profile(mname)
            if pat == "none" or amult <= 0.0:
                continue
            mask = v_mat == mi
            if not np.any(mask):
                continue
            q = p[mask]
            x, y, z = q[:, 0], q[:, 1], q[:, 2]
            if pat == "stone":
                # Hand-chiseled ishigaki masonry courses + carved granite facets
                row = z * freq * 2.4
                col = (x + y) * freq * 1.8 + np.floor(row) * 0.5
                block_seam = np.abs(np.sin(row * math.pi)) * np.abs(np.sin(col * math.pi))
                chisel = np.sin(x * freq * 5.2 + z * freq * 4.1) * np.cos(y * freq * 4.8) * 0.35
                d = (block_seam ** 0.55 - 0.55) * 0.8 + chisel
            elif pat == "volcanic":
                n1 = np.sin(x * freq * 3.2 + np.cos(z * freq * 2.9)) * np.cos(y * freq * 3.0)
                n2 = np.sin((x - y) * freq * 6.0 + z * freq * 4.8)
                d = (1.0 - np.abs(n1)) * 0.72 + n2 * 0.28 - 0.45
            elif pat == "kawara":
                # Ribbed ceramic tile barrel undulations + overlapping drip edges
                d = np.sin((x + y) * freq * 3.8) * 0.60 + np.sin(z * freq * 5.4) * 0.40
            elif pat == "wood":
                # Carved cedar grain striations along timber axes
                d = np.sin(z * freq * 1.4 + np.sin((x + y) * freq * 4.8) * 1.6) * 0.65 + np.cos((x - y) * freq * 6.2) * 0.35
            elif pat == "plaster":
                # Hand-troweled shikkui lime plaster organic surface undulation
                d = np.sin(x * freq * 2.1 + z * freq * 1.9) * np.cos(y * freq * 2.3 - z * freq * 1.7)
            elif pat == "fabric":
                # Flowing cloth / banner pleats & woven hemp strands
                d = np.sin(x * freq * 3.6 + z * freq * 1.5) * 0.65 + np.cos(y * freq * 3.2 - z * freq * 1.8) * 0.35
            else:  # metal hammered sheen
                d = np.sin(x * freq * 4.5) * np.cos(y * freq * 4.5) * np.sin(z * freq * 4.5)

            disp[mask] = d * (amp_world * amult)

        coords += normals * disp[:, None]
        me.vertices.foreach_set("co", coords.ravel())
        me.update()

    # Exact LOD0 triangle budget calibration (protecting Komainu >= 20k, Chochin & GateDoors!)
    # 1) Cap Komainu pair gently around ~24,000 tris combined so they stay museum-grade (20k+)
    #    without starving the main landmark architecture!
    komainu_list = [m for m in meshes if "komainu" in m.name.lower()]
    if komainu_list:
        k_tris = sum(get_mesh_tri_count(m) for m in komainu_list)
        if k_tris > 26500:
            k_ratio = 23500.0 / float(k_tris)
            for km in komainu_list:
                set_active_and_select([km], active=km)
                dec = km.modifiers.new(name="AAA_KomainuCalibrate", type="DECIMATE")
                dec.decimate_type = "COLLAPSE"
                dec.ratio = max(0.30, min(0.98, k_ratio))
                dec.use_collapse_triangulate = True
                bpy.ops.object.modifier_apply(modifier=dec.name)
                km.data.polygons.foreach_set("use_smooth", [True] * len(km.data.polygons))

    # 2) Iterative exact LOD0 calibration until strictly inside [target_min_tris, target_max_tris]
    total_tris = sum(get_mesh_tri_count(m) for m in meshes)
    target_mid = int(0.5 * (target_min_tris + target_max_tris))
    for cal_iter in range(4):
        if total_tris <= target_max_tris:
            break
        prot_tris = sum(get_mesh_tri_count(m) for m in meshes if m.name in protected)
        flex_meshes = [m for m in meshes if m.name not in protected and get_mesh_tri_count(m) > 1500]
        flex_tris = sum(get_mesh_tri_count(m) for m in flex_meshes)
        if flex_meshes and (target_mid - prot_tris) > 8000 and cal_iter < 2:
            ratio = (target_mid - prot_tris) / float(max(flex_tris, 1))
            targets = flex_meshes
        else:
            # Keep Komainu pair >= 21,000 tris even if we need to trim non-Komainu protected meshes
            non_k = [m for m in meshes if "komainu" not in m.name.lower() and get_mesh_tri_count(m) > 1500]
            k_tot = sum(get_mesh_tri_count(m) for m in meshes if "komainu" in m.name.lower())
            non_k_tot = sum(get_mesh_tri_count(m) for m in non_k)
            if non_k and (target_mid - k_tot) > 8000:
                ratio = (target_mid - k_tot) / float(max(non_k_tot, 1))
                targets = non_k
            else:
                ratio = target_mid / float(max(total_tris, 1))
                targets = [m for m in meshes if get_mesh_tri_count(m) > 1500]

        for m in targets:
            set_active_and_select([m], active=m)
            dec = m.modifiers.new(name=f"AAA_ArchCal_{cal_iter}", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = max(0.08, min(0.98, ratio))
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)
            m.data.polygons.foreach_set("use_smooth", [True] * len(m.data.polygons))

        total_tris = sum(get_mesh_tri_count(m) for m in meshes)

    print(
        f"[Arch Sculpt] LOD0 tris={total_tris:,} (target {target_min_tris:,}..{target_max_tris:,}) "
        f"in {time.perf_counter()-t0:.1f}s",
        flush=True,
    )
    return total_tris


# ---------------------------------------------------------------------------
# 6. Fast Unified Non-Overlapping UVMap Atlas Builder (Architecture-Optimized)
# ---------------------------------------------------------------------------
def build_arch_uv_atlas(meshes: list[bpy.types.Object], angle_deg: float = 78.0, margin: float = 0.0005) -> float:
    """
    Pack ALL meshes of the building into one unified non-overlapping 'UVMap' while keeping
    'UVSource' intact for source texture + team-color alpha sampling during Cycles baking.
    Uses fast CONVEX island packing with tight scaled margin so 80k-tri tiled buildings
    unwrap in ~2-4s with high 0.50-0.75 UV texel density!
    """
    t0 = time.perf_counter()
    for m in meshes:
        uvs = m.data.uv_layers
        if "UVMap" in uvs:
            uvs.remove(uvs["UVMap"])
        new_uv = uvs.new(name="UVMap")
        uvs.active = new_uv
        new_uv.active = True
        new_uv.active_render = False

    bpy.context.scene.tool_settings.use_uv_select_sync = True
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
        rotate_method="CARDINAL",
        scale=True,
        margin=margin,
        margin_method="SCALED",
        shape_method="CONVEX",
    )
    bpy.ops.object.mode_set(mode="OBJECT")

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
        f"[UV Atlas] Packed {len(meshes)} building meshes in {time.perf_counter()-t0:.1f}s | UV area={total_uv_area:.3f}",
        flush=True,
    )
    return total_uv_area


# ---------------------------------------------------------------------------
# 7. Architectural Material Micro-Bump & Cycles OptiX 4K/2K Baking (with Team Alpha!)
# ---------------------------------------------------------------------------
def _classify_arch_comic_props(mat_name: str, has_emission: bool, metallic: float) -> tuple[str, float, float, float]:
    """Return (bump_style, ink_weight, hatch_weight, sss_weight) for architectural surfaces."""
    ml = mat_name.lower()
    if any(k in ml for k in ("chochin", "lantern", "window", "shoji")):
        return ("paper", 0.52, 0.14, 0.94)
    if any(k in ml for k in ("fire", "ember", "hellfire", "portal", "rune", "spirit")):
        return ("energy", 0.28, 0.06, 0.88)
    if any(k in ml for k in ("water",)):
        return ("water", 0.45, 0.12, 0.35)
    if any(k in ml for k in ("ishigaki", "stone", "granite", "moss", "pedestal", "furnace")):
        return ("stone", 0.92, 0.68, 0.06)
    if any(k in ml for k in ("obsidian",)):
        return ("volcanic", 0.95, 0.80, 0.08)
    if any(k in ml for k in ("kawara", "roof")):
        return ("kawara", 0.90, 0.62, 0.05)
    if any(k in ml for k in ("cedar", "timber", "wood", "plank", "bamboo", "tate", "barrel")):
        return ("wood", 0.86, 0.56, 0.10)
    if any(k in ml for k in ("shikkui", "plaster")):
        return ("plaster", 0.78, 0.44, 0.12)
    if any(k in ml for k in ("banner", "noren", "cloth", "team", "shide", "carpet", "rope", "shimenawa", "straw", "thatch")):
        return ("fabric", 0.82, 0.52, 0.62)
    if any(k in ml for k in ("rice",)):
        return ("fabric", 0.76, 0.42, 0.72)
    if any(k in ml for k in ("gold", "bronze", "brass", "iron", "steel", "ore")) or metallic > 0.5:
        return ("metal", 0.86, 0.38, 0.04)
    if any(k in ml for k in ("lacquer", "vermilion")):
        return ("lacquer", 0.88, 0.48, 0.08)
    # 0 A.D. MainMat / FortMat / TenshuMat
    return ("atlas", 0.86, 0.58, 0.12)


def _find_base_color_tex_node(bsdf: bpy.types.Node) -> bpy.types.Node | None:
    """Walk upstream from BSDF Base Color to locate the source TEX_IMAGE node (if any)."""
    bc = bsdf.inputs.get("Base Color")
    if not bc or not bc.is_linked:
        return None
    visited = set()
    stack = [bc.links[0].from_node]
    while stack:
        nd = stack.pop()
        if nd in visited:
            continue
        visited.add(nd)
        if nd.type == "TEX_IMAGE" and nd.image is not None:
            return nd
        for inp in nd.inputs:
            if inp.is_linked:
                stack.append(inp.links[0].from_node)
    return None


def _image_has_team_alpha(img: bpy.types.Image) -> bool:
    """Check whether a source RGBA texture actually contains alpha < 0.90 team-mask regions."""
    if img is None or img.size[0] == 0 or img.size[1] == 0 or img.channels < 4:
        return False
    # Fast check via NumPy on pixels (max 1024x1024 so <3ms!)
    buf = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    a = buf[3::4]
    return float((a < 0.90).mean()) > 0.0005


def enhance_building_materials(meshes: list[bpy.types.Object], asset_scale: float = 1.0) -> dict[str, dict]:
    """
    Attach architectural procedural 3D micro-detail bump onto BSDF Normal (respecting any
    existing 0 A.D. Normal Map!), set CHANNEL_PACKED alpha mode on RGBA source textures so
    team-color banner pixels NEVER lose RGB, and record comic/team-alpha metadata.
    """
    mat_meta: dict[str, dict] = {}
    visited = set()
    tex_scale = max(0.35, 3.0 / max(asset_scale, 1.0))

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

            # Ensure RGBA source baseColor textures use CHANNEL_PACKED (prevents alpha=0 RGB zeroing!)
            bc_tex = _find_base_color_tex_node(bsdf)
            has_src_team_alpha = False
            if bc_tex is not None and bc_tex.image is not None:
                if bc_tex.image.channels == 4:
                    bc_tex.image.alpha_mode = "CHANNEL_PACKED"
                    has_src_team_alpha = _image_has_team_alpha(bc_tex.image)

            ml = mat.name.lower()
            is_sculpted_team_mat = any(k in ml for k in ("clanbanner", "teamnoren", "teamtrim", "teamcloth", "teamflag"))

            em_str_sock = bsdf.inputs.get("Emission Strength")
            em_col_sock = bsdf.inputs.get("Emission Color")
            has_em = False
            if em_str_sock and (em_str_sock.is_linked or em_str_sock.default_value > 0.05):
                if em_col_sock and (em_col_sock.is_linked or max(em_col_sock.default_value[:3]) > 0.05):
                    has_em = True
            met_val = bsdf.inputs["Metallic"].default_value if not bsdf.inputs["Metallic"].is_linked else 0.3

            bump_style, ink_w, hatch_w, sss_w = _classify_arch_comic_props(mat.name, has_em, met_val)
            mat_meta[mat.name] = {
                "bump_style": bump_style,
                "ink": ink_w,
                "hatch": hatch_w,
                "sss": sss_w,
                "has_emission": has_em,
                "has_src_team_alpha": has_src_team_alpha,
                "is_sculpted_team_mat": is_sculpted_team_mat,
            }

            if bump_style in ("paper", "energy"):
                continue

            norm_in = bsdf.inputs.get("Normal")
            has_existing_nrm = bool(norm_in and norm_in.is_linked)

            tc = nt.nodes.new("ShaderNodeTexCoord")
            tc.location = (-940, -440)
            bump = nt.nodes.new("ShaderNodeBump")
            bump.location = (-260, -440)
            bump.inputs["Distance"].default_value = 0.028 * max(asset_scale * 0.25, 0.5)

            if bump_style == "stone":
                vor = nt.nodes.new("ShaderNodeTexVoronoi")
                vor.feature = "DISTANCE_TO_EDGE"
                vor.inputs["Scale"].default_value = 14.0 * tex_scale
                vor.location = (-700, -380)
                nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])

                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.inputs["Scale"].default_value = 42.0 * tex_scale
                noi.inputs["Detail"].default_value = 7.0
                noi.inputs["Roughness"].default_value = 0.68
                noi.location = (-700, -580)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])

                mix = nt.nodes.new("ShaderNodeMath")
                mix.operation = "MULTIPLY_ADD"
                mix.inputs[1].default_value = 0.58
                mix.location = (-480, -440)
                nt.links.new(vor.outputs["Distance"], mix.inputs[0])
                nt.links.new(noi.outputs["Fac"], mix.inputs[2])
                bump.inputs["Strength"].default_value = 0.40 if has_existing_nrm else 0.78
                nt.links.new(mix.outputs["Value"], bump.inputs["Height"])

            elif bump_style == "volcanic":
                vor = nt.nodes.new("ShaderNodeTexVoronoi")
                vor.feature = "DISTANCE_TO_EDGE"
                vor.inputs["Scale"].default_value = 12.0 * tex_scale
                vor.location = (-700, -380)
                nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])

                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.noise_type = "RIDGED_MULTIFRACTAL"
                noi.inputs["Scale"].default_value = 26.0 * tex_scale
                noi.inputs["Detail"].default_value = 7.0
                noi.location = (-700, -580)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])

                mix = nt.nodes.new("ShaderNodeMath")
                mix.operation = "MULTIPLY_ADD"
                mix.inputs[1].default_value = 0.62
                mix.location = (-480, -440)
                nt.links.new(vor.outputs["Distance"], mix.inputs[0])
                nt.links.new(noi.outputs["Fac"], mix.inputs[2])
                bump.inputs["Strength"].default_value = 0.48 if has_existing_nrm else 0.84
                nt.links.new(mix.outputs["Value"], bump.inputs["Height"])

            elif bump_style in ("wood", "kawara"):
                wav = nt.nodes.new("ShaderNodeTexWave")
                wav.wave_type = "BANDS"
                wav.bands_direction = "Z" if bump_style == "wood" else "DIAGONAL"
                wav.inputs["Scale"].default_value = 26.0 * tex_scale
                wav.inputs["Distortion"].default_value = 4.2 if bump_style == "wood" else 1.4
                wav.inputs["Detail"].default_value = 5.0
                wav.location = (-680, -440)
                nt.links.new(tc.outputs["Object"], wav.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.34 if has_existing_nrm else 0.64
                nt.links.new(wav.outputs["Fac"], bump.inputs["Height"])

            elif bump_style == "fabric":
                wav = nt.nodes.new("ShaderNodeTexWave")
                wav.wave_type = "BANDS"
                wav.bands_direction = "DIAGONAL"
                wav.inputs["Scale"].default_value = 38.0 * tex_scale
                wav.inputs["Distortion"].default_value = 2.4
                wav.inputs["Detail"].default_value = 4.0
                wav.location = (-680, -440)
                nt.links.new(tc.outputs["Object"], wav.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.34 if has_existing_nrm else 0.56
                nt.links.new(wav.outputs["Fac"], bump.inputs["Height"])

            elif bump_style == "water":
                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.inputs["Scale"].default_value = 22.0 * tex_scale
                noi.inputs["Detail"].default_value = 4.0
                noi.location = (-680, -440)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.38
                nt.links.new(noi.outputs["Fac"], bump.inputs["Height"])

            else:  # atlas, plaster, metal, lacquer
                noi = nt.nodes.new("ShaderNodeTexNoise")
                noi.inputs["Scale"].default_value = 36.0 * tex_scale
                noi.inputs["Detail"].default_value = 6.0
                noi.inputs["Roughness"].default_value = 0.60
                noi.location = (-680, -440)
                nt.links.new(tc.outputs["Object"], noi.inputs["Vector"])
                bump.inputs["Strength"].default_value = 0.28 if has_existing_nrm else 0.48
                nt.links.new(noi.outputs["Fac"], bump.inputs["Height"])

            if norm_in is not None:
                if norm_in.is_linked:
                    orig_src = norm_in.links[0].from_socket
                    nt.links.remove(norm_in.links[0])
                    nt.links.new(orig_src, bump.inputs["Normal"])
                nt.links.new(bump.outputs["Normal"], norm_in)

    return mat_meta


def _wire_building_emit_mode(
    mats: list[bpy.types.Material],
    mat_meta: dict[str, dict],
    mode: str,
    ao_dist: float = 0.90,
) -> None:
    """
    Temporarily wire proxy materials for exact Cycles bake channels:
      'bsdf', 'albedo', 'team_alpha', 'rm_curv', 'mask_ihs', 'emission', 'ao_contact'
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

        if mode == "bsdf":
            nt.links.new(bsdf.outputs["BSDF"], surf_in)
            continue

        em = nt.nodes.new("ShaderNodeEmission")
        em.name = "__BK_Emit"
        em.inputs["Strength"].default_value = 1.0
        nt.links.new(em.outputs["Emission"], surf_in)

        meta = mat_meta.get(mat.name, {"ink": 0.84, "hatch": 0.54, "sss": 0.12})

        if mode == "albedo":
            bc = bsdf.inputs["Base Color"]
            if bc.is_linked:
                nt.links.new(bc.links[0].from_socket, em.inputs["Color"])
            else:
                em.inputs["Color"].default_value = tuple(bc.default_value)

        elif mode == "team_alpha":
            # 0.0 = Team-colored clan banner / curtain / noren / trim
            # 1.0 = Neutral stone / wood / roof / plaster / gold / lantern
            if meta.get("is_sculpted_team_mat", False):
                em.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
            elif meta.get("has_src_team_alpha", False):
                bc_tex = _find_base_color_tex_node(bsdf)
                if bc_tex is not None:
                    comb = nt.nodes.new("ShaderNodeCombineColor")
                    comb.name = "__BK_TAComb"
                    nt.links.new(bc_tex.outputs["Alpha"], comb.inputs["Red"])
                    nt.links.new(bc_tex.outputs["Alpha"], comb.inputs["Green"])
                    nt.links.new(bc_tex.outputs["Alpha"], comb.inputs["Blue"])
                    nt.links.new(comb.outputs["Color"], em.inputs["Color"])
                else:
                    em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
            else:
                em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)

        elif mode == "rm_curv":
            comb = nt.nodes.new("ShaderNodeCombineColor")
            comb.name = "__BK_Comb"
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            geo.name = "__BK_Geo"
            mr = nt.nodes.new("ShaderNodeMapRange")
            mr.name = "__BK_MR"
            mr.clamp = True
            mr.inputs["From Min"].default_value = 0.44
            mr.inputs["From Max"].default_value = 0.56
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
            em.inputs["Color"].default_value = (meta["ink"], meta["hatch"], meta["sss"], 1.0)

        elif mode == "emission":
            em_col = bsdf.inputs.get("Emission Color")
            em_str = bsdf.inputs.get("Emission Strength")
            strength_val = float(em_str.default_value) if (em_str and not em_str.is_linked) else 1.0
            if em_str and not em_str.is_linked and strength_val <= 1e-4:
                em.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
            elif em_col is not None:
                scale_f = min(1.0, strength_val / 2.2) if not (em_str and em_str.is_linked) else 1.0
                if em_col.is_linked:
                    mul = nt.nodes.new("ShaderNodeVectorMath")
                    mul.name = "__BK_EmMul"
                    mul.operation = "SCALE"
                    mul.inputs["Scale"].default_value = scale_f
                    nt.links.new(em_col.links[0].from_socket, mul.inputs[0])
                    nt.links.new(mul.outputs["Vector"], em.inputs["Color"])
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

        elif mode == "ao_contact":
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


def bake_building_textures(
    asset_name: str,
    meshes: list[bpy.types.Object],
    mat_meta: dict[str, dict],
    resolution: int = 4096,
    has_team_color: bool = True,
) -> Path:
    """
    Bake all 5 PBR + Ukiyo-e Comic texture maps for a building using RTX 4060 OptiX GPU.
    CRITICAL CONCURRENCY: Acquires tools/godot_4k_pipeline/.optix_gpu.lock ONLY during
    the Cycles GPU baking block, releasing it immediately before NumPy compositing & PNG save!
    """
    t0 = time.perf_counter()
    scene = bpy.context.scene
    out_dir = OUT_TEX_ROOT / asset_name
    out_dir.mkdir(parents=True, exist_ok=True)

    orig_hide_render = {o.name: o.hide_render for o in bpy.data.objects}
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = True

    proxy = _make_bake_proxy(meshes, "__AAA_BakeProxy")
    proxy.hide_render = False

    proxy_mats = []
    for idx, sl in enumerate(proxy.material_slots):
        if sl.material:
            orig_name = sl.material.name
            cm = sl.material.copy()
            proxy.material_slots[idx].material = cm
            proxy_mats.append(cm)
            if orig_name in mat_meta:
                mat_meta[cm.name] = mat_meta[orig_name]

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

    margin_px = 14 if resolution >= 4096 else 8
    bb_pts = [proxy.matrix_world @ Vector(c) for c in proxy.bound_box]
    proxy_diag = max(
        (
            Vector((max(p.x for p in bb_pts), max(p.y for p in bb_pts), max(p.z for p in bb_pts)))
            - Vector((min(p.x for p in bb_pts), min(p.y for p in bb_pts), min(p.z for p in bb_pts)))
        ).length,
        1.5,
    )
    ao_dist = proxy_diag * 0.13

    def run_bake(bake_type: str, samples: int) -> np.ndarray:
        scene.cycles.samples = samples
        set_active_and_select([proxy], active=proxy)
        kwargs = dict(
            type=bake_type,
            margin=margin_px,
            margin_type="EXTEND",
            use_clear=True,
            uv_layer="UVMap",
        )
        if bake_type == "NORMAL":
            kwargs.update(normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
        bpy.ops.object.bake(**kwargs)
        return _image_to_numpy(bake_img)

    # === CRITICAL SECTION: ONLY Cycles OptiX GPU baking holds .optix_gpu.lock! ===
    with optix_gpu_lock(asset_name):
        t_gpu = time.perf_counter()
        print(f"[Bake {resolution}] {asset_name}: 1/7 Albedo...", flush=True)
        _wire_building_emit_mode(proxy_mats, mat_meta, "albedo")
        albedo_lin = run_bake("EMIT", samples=1)[:, :, :3].copy()

        if has_team_color:
            print(f"[Bake {resolution}] {asset_name}: 2/7 Team-Color Alpha Mask...", flush=True)
            _wire_building_emit_mode(proxy_mats, mat_meta, "team_alpha")
            ta_rgba = run_bake("EMIT", samples=1)
            team_alpha = np.where(ta_rgba[:, :, 3] > 0.5, ta_rgba[:, :, 0], 1.0).copy()
        else:
            team_alpha = np.ones((resolution, resolution), dtype=np.float32)

        print(f"[Bake {resolution}] {asset_name}: 3/7 Curvature/Roughness/Metallic...", flush=True)
        _wire_building_emit_mode(proxy_mats, mat_meta, "rm_curv")
        rm_curv = run_bake("EMIT", samples=1)[:, :, :3].copy()

        print(f"[Bake {resolution}] {asset_name}: 4/7 Comic Mask (Ink/Hatch/SSS)...", flush=True)
        _wire_building_emit_mode(proxy_mats, mat_meta, "mask_ihs")
        ihs = run_bake("EMIT", samples=1)[:, :, :3].copy()

        print(f"[Bake {resolution}] {asset_name}: 5/7 Emission...", flush=True)
        _wire_building_emit_mode(proxy_mats, mat_meta, "emission")
        emission_lin = run_bake("EMIT", samples=1)[:, :, :3].copy()

        print(f"[Bake {resolution}] {asset_name}: 6/7 Tangent Normal (+X +Y +Z OpenGL)...", flush=True)
        _wire_building_emit_mode(proxy_mats, mat_meta, "bsdf")
        normal_rgb = run_bake("NORMAL", samples=1)[:, :, :3].copy()

        print(f"[Bake {resolution}] {asset_name}: 7/7 Contact AO (dist={ao_dist:.2f}m, OptiX)...", flush=True)
        _wire_building_emit_mode(proxy_mats, mat_meta, "ao_contact", ao_dist=ao_dist)
        ao_rgba = run_bake("EMIT", samples=4)
        ao_raw = np.where(ao_rgba[:, :, 3] > 0.5, ao_rgba[:, :, 0], 1.0).copy()
        print(f"[GPU Lock] Released OptiX lock for {asset_name} after {time.perf_counter()-t_gpu:.1f}s", flush=True)
    # === GPU LOCK RELEASED — CPU NumPy Compositing & PNG Saving Runs 100% Lock-Free! ===

    pointiness = rm_curv[:, :, 0]
    roughness = np.clip(rm_curv[:, :, 1], 0.06, 0.98)
    metallic = np.clip(rm_curv[:, :, 2], 0.0, 1.0)
    ink_w, hatch_w, sss_w = ihs[:, :, 0], ihs[:, :, 1], ihs[:, :, 2]

    nx = normal_rgb[:, :, 0] * 2.0 - 1.0
    ny = normal_rgb[:, :, 1] * 2.0 - 1.0
    nz = np.maximum(normal_rgb[:, :, 2] * 2.0 - 1.0, 0.06)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    normal_clean = np.stack(((nx / nlen) * 0.5 + 0.5, (ny / nlen) * 0.5 + 0.5, (nz / nlen) * 0.5 + 0.5), axis=-1)

    ao = np.clip(0.24 + 0.76 * np.clip(ao_raw, 0.0, 1.0), 0.24, 1.0)

    # Crisp micro-curvature from baked tangent normal divergence
    dnx = np.roll(nx, -1, axis=1) - np.roll(nx, 1, axis=1)
    dny = np.roll(ny, 1, axis=0) - np.roll(ny, -1, axis=0)
    micro_curv = np.clip(0.5 - 0.35 * (dnx + dny), 0.0, 1.0)
    cavity = np.clip(0.52 * pointiness + 0.24 * micro_curv + 0.24 * ao, 0.0, 1.0)

    crevice_boost = np.clip((0.56 - ao) * 1.35, 0.0, 0.34) + np.clip((0.46 - cavity) * 1.05, 0.0, 0.24)
    ink_final = np.clip(ink_w + crevice_boost, 0.0, 1.0)

    em_lum = 0.299 * emission_lin[:, :, 0] + 0.587 * emission_lin[:, :, 1] + 0.114 * emission_lin[:, :, 2]
    em_suppress = np.clip(1.0 - em_lum * 2.5, 0.0, 1.0)
    hatch_final = np.clip(hatch_w * (0.45 + 0.55 * (1.0 - ao * 0.65)) * em_suppress, 0.0, 1.0)

    # Ukiyo-e pigment richness & crevice depth on Albedo
    albedo_srgb = _linear_to_srgb(albedo_lin)
    lum = (0.299 * albedo_srgb[:, :, 0] + 0.587 * albedo_srgb[:, :, 1] + 0.114 * albedo_srgb[:, :, 2])[:, :, None]
    albedo_srgb = np.clip(lum + (albedo_srgb - lum) * 1.10, 0.0, 1.0)
    albedo_srgb = np.clip(albedo_srgb * (0.89 + 0.20 * cavity[:, :, None]), 0.0, 1.0)

    # Ensure team-color masked cloth pixels stay bright enough to take vibrant clan colors cleanly
    ta_clean = np.clip(team_alpha, 0.0, 1.0)
    team_pix = ta_clean < 0.35
    if np.any(team_pix):
        albedo_srgb[team_pix] = np.maximum(albedo_srgb[team_pix], 0.52)

    albedo_rgba = np.ones((resolution, resolution, 4), dtype=np.float32)
    albedo_rgba[:, :, :3] = albedo_srgb
    albedo_rgba[:, :, 3] = ta_clean

    orm_rgb = np.stack((ao, roughness, metallic), axis=-1)
    comic_rgba = np.stack((cavity, ink_final, hatch_final, np.clip(sss_w, 0.0, 1.0)), axis=-1)
    emission_srgb = _linear_to_srgb(emission_lin)

    _save_numpy_png(albedo_rgba, out_dir / "albedo.png", rgba=True)
    _save_numpy_png(normal_clean, out_dir / "normal.png", rgba=False)
    _save_numpy_png(orm_rgb, out_dir / "orm.png", rgba=False)
    _save_numpy_png(comic_rgba, out_dir / "comic_mask.png", rgba=True)
    _save_numpy_png(emission_srgb, out_dir / "emission.png", rgba=False)

    # Cleanup temporary proxy, materials & bake image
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

    team_pct = float((ta_clean < 0.5).mean() * 100.0)
    print(
        f"[Bake {resolution}] {asset_name} saved in {time.perf_counter()-t0:.1f}s -> {out_dir} "
        f"(AO={ao.mean():.3f}, Cav={cavity.mean():.3f}, TeamA<0.5={team_pct:.1f}%, EmMax={emission_srgb.max():.3f})",
        flush=True,
    )
    return out_dir


# ---------------------------------------------------------------------------
# 8. Static Mesh Joining & 4-Tier Building LOD Generator (with Gate Pivot Support!)
# ---------------------------------------------------------------------------
def join_static_meshes(objs: list[bpy.types.Object], target_name: str) -> bpy.types.Object:
    """Apply transforms cleanly and join static building sub-meshes into a single clean mesh."""
    if len(objs) == 1:
        obj = objs[0]
        set_active_and_select([obj], active=obj)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        obj.name = target_name
        obj.data.name = target_name
        return obj

    for o in objs:
        set_active_and_select([o], active=o)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    set_active_and_select(objs, active=objs[0])
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = target_name
    joined.data.name = target_name
    return joined


def create_empty_mesh(name: str, loc: Vector = Vector((0.0, 0.0, 0.0))) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    obj.location = loc.copy()
    bpy.context.collection.objects.link(obj)
    return obj


def finalize_building_lods(
    meshes: list[bpy.types.Object],
    export_mat: bpy.types.Material,
    pivot_parents: dict[str, Vector] | None = None,
    lod_ratios: tuple[float, float, float] = (0.42, 0.15, 0.035),
    min_lod3_tris: int = 160,
) -> dict[str, list[bpy.types.Object]]:
    """
    Strip UVSource, bind unified export material, generate 4-tier LODs (_LOD0.._LOD3),
    and (for bldg_jp_gate) parent GateDoor_L_LOD0..3 & GateDoor_R_LOD0..3 under exact
    Empty hinge pivot nodes GateDoor_L @ (-1.55, 0, 0) & GateDoor_R @ (1.55, 0, 0)!
    """
    t0 = time.perf_counter()
    pivots = pivot_parents or {}
    lod_groups: dict[str, list[bpy.types.Object]] = {}

    for m in meshes:
        base_name = m.name
        uvs = m.data.uv_layers
        if "UVSource" in uvs and "UVMap" in uvs:
            uvs.remove(uvs["UVSource"])
        if "UVMap" in uvs:
            uvs["UVMap"].active = True
            uvs["UVMap"].active_render = True

        m.data.materials.clear()
        m.data.materials.append(export_mat)
        for p in m.data.polygons:
            p.material_index = 0
            p.use_smooth = True

        # Rename LOD0 FIRST so base_name is freed for Empty pivot node (zero .001 collision!)
        m.data.validate(verbose=False)
        m.name = f"{base_name}_LOD0"
        m.data.name = f"{base_name}_LOD0"

        # Optional hinge pivot Empty node (e.g., GateDoor_L / GateDoor_R!)
        pivot_obj = None
        if base_name in pivots:
            piv_loc = pivots[base_name]
            pivot_obj = bpy.data.objects.new(base_name, None)
            pivot_obj.empty_display_type = "PLAIN_AXES"
            pivot_obj.location = piv_loc.copy()
            bpy.context.collection.objects.link(pivot_obj)
            # Reparent mesh under pivot at local (0,0,0) keeping local hinge-relative vertices intact!
            m.parent = pivot_obj
            m.matrix_parent_inverse = Matrix.Identity(4)
            m.location = Vector((0.0, 0.0, 0.0))
            m.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
            m.scale = Vector((1.0, 1.0, 1.0))

        lod_list = [m]
        lod0_tris = get_mesh_tri_count(m)

        for li, ratio in enumerate(lod_ratios, start=1):
            dup = m.copy()
            dup.data = m.data.copy()
            dup.name = f"{base_name}_LOD{li}"
            dup.data.name = f"{base_name}_LOD{li}"
            bpy.context.collection.objects.link(dup)
            if pivot_obj is not None:
                dup.parent = pivot_obj
                dup.matrix_parent_inverse = Matrix.Identity(4)
                dup.location = Vector((0.0, 0.0, 0.0))

            set_active_and_select([dup], active=dup)
            floor_tris = min_lod3_tris if li == 3 else (min_lod3_tris * 2 if li == 2 else min_lod3_tris * 4)
            eff_ratio = max(ratio, min(0.95, floor_tris / max(1, lod0_tris)))

            dec = dup.modifiers.new(name=f"LOD{li}_Decimate", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = eff_ratio
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)
            dup.data.validate(verbose=False)
            dup.data.polygons.foreach_set("use_smooth", [True] * len(dup.data.polygons))
            lod_list.append(dup)

        lod_groups[base_name] = lod_list

    totals = [sum(get_mesh_tri_count(lod_groups[b][i]) for b in lod_groups) for i in range(4)]
    print(
        f"[LODs] Generated 4 tiers in {time.perf_counter()-t0:.1f}s | "
        f"LOD0={totals[0]:,} LOD1={totals[1]:,} LOD2={totals[2]:,} LOD3={totals[3]:,}",
        flush=True,
    )
    return lod_groups


def _get_world_bbox(meshes: list[bpy.types.Object]) -> tuple[Vector, Vector]:
    pts = [m.matrix_world @ Vector(c) for m in meshes for c in m.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


# ---------------------------------------------------------------------------
# 9. Bespoke Architectural Sculpting Routines for All 22 Buildings
# ---------------------------------------------------------------------------
def _sculpt_castle(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    bldg_jp_castle (72k-88k tris, 4096x4096):
      - Volumetric interlocking ishigaki cornerstones
      - 3D kawara roof tiles + mune ridges + gold eave medallions across fortress & tenshu tiers
      - Carved masugumi roof eave brackets on tenshu tiers
      - Museum-grade gilded Shachihoko dragon-carp finials crowning the summit
      - Warm glowing shoji castle windows (emission.png!) on upper tenshu stories
      - Waving 3D clan nobori banners (alpha=0.0 team mask!)
    """
    shachi = next((m for m in meshes if "shachihoko" in m.name.lower()), None)
    main_parts = [m for m in meshes if m != shachi]
    castle_main = join_static_meshes(main_parts, "Castle_Main")
    mn, mx = _get_world_bbox([castle_main])

    sc = ArchSculptor(castle_main, world_space=True)
    # 1) 3D Kawara tiles across all multi-tier roofs (gold-stamped eave medallions!)
    sc.add_kawara_roof_system([castle_main], max_tiles=340, tile_radius=0.062, eave_gold_medallions=True, min_z=1.5)
    # 2) Massive battered ishigaki granite cornerstones (sangi-zumi quoins)
    sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.2, z_top=2.35, inset_frac=0.90, courses=6)
    # 3) Carved masugumi brackets under lower & upper tenshu eaves
    sc.add_masugumi_brackets((0.0, 0.0), (2.75, 2.75), z_level=4.35, count_per_side=4, scale=0.95)
    sc.add_masugumi_brackets((0.0, 0.0), (1.35, 1.35), z_level=7.85, count_per_side=3, scale=0.82)
    # 4) Warm glowing shoji castle windows on 3rd & 4th tenshu tiers (bright in emission.png!)
    for wz, wr, ww, wh in ((5.45, 1.56, 0.62, 0.72), (7.05, 1.38, 0.56, 0.68), (8.65, 1.15, 0.50, 0.60)):
        for n_dir in (Vector((0, -1, 0)), Vector((0, 1, 0)), Vector((-1, 0, 0)), Vector((1, 0, 0))):
            sc.add_glowing_window(Vector((n_dir.x * wr, n_dir.y * wr, wz)), n_dir, width=ww, height=wh)
    # 5) Four waving Sengoku clan nobori banners flanking fortress ramparts (alpha=0.0!)
    for sx, sy, yaw in ((-3.55, -3.75, 0.25), (3.55, -3.75, 2.85), (-3.55, 3.65, -0.35), (3.55, 3.65, -2.75)):
        sc.add_clan_nobori_banner(Vector((sx, sy, 0.0)), height=3.15, flag_width=0.68, flag_height=1.78, facing_yaw=yaw)
    # 6) Entryway glowing stone braziers flanking front stairs
    for sx in (-1.55, 1.55):
        sc.add_stone_brazier(Vector((sx, -4.15, 0.0)), scale=0.92, fire_mat="AAA_ForgeEmberGlow")
    sc.commit()

    # Upgrade Castle_GoldenShachihoko into museum-sculpted gilded twin dragon-carps!
    out_meshes = [castle_main]
    if shachi is not None:
        set_active_and_select([shachi], active=shachi)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        shachi.name = "Castle_GoldenShachihoko"
        sc_s = ArchSculptor(shachi, world_space=True)
        smn, smx = _get_world_bbox([shachi])
        sz_base = smn.z
        sc_s.add_shachihoko_finial(Vector((-0.62, 0.0, sz_base)), Vector((-1.0, 0.0, 0.0)), scale=1.18)
        sc_s.add_shachihoko_finial(Vector((0.62, 0.0, sz_base)), Vector((1.0, 0.0, 0.0)), scale=1.18)
        sc_s.commit()
        out_meshes.append(shachi)

    return out_meshes, {"Castle_Main": 1, "Castle_GoldenShachihoko": 1}, {"Castle_GoldenShachihoko"}


def _sculpt_tc(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    bldg_jp_tc (65k-80k tris, 4096x4096):
      - 3D kawara roof tiles + gilded eave medallions + veranda masugumi beams
      - Museum-sculpted high-poly Komainu lion-dogs (20k+ tris combined!)
      - Warm glowing hanging chochin paper lanterns (TC_Chochin_Lanterns -> Godot SSS!)
      - Waving 3D clan nobori war banners (alpha=0.0!)
    """
    komainus = [m for m in meshes if "komainu" in m.name.lower()]
    main_parts = [m for m in meshes if m not in komainus]
    tc_main = join_static_meshes(main_parts, "TC_Main")
    mn, mx = _get_world_bbox([tc_main])

    # 1) Museum-grade Komainu upgrade (keep separate so they get 20k+ tris combined!)
    sculpt_komainu_museum_upgrade(komainus)

    # 2) Architectural sculpting on TC_Main
    sc = ArchSculptor(tc_main, world_space=True)
    sc.add_kawara_roof_system([tc_main], max_tiles=300, tile_radius=0.060, eave_gold_medallions=True, min_z=1.5)
    sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=1.35, inset_frac=0.88, courses=4)
    sc.add_masugumi_brackets((0.0, 0.0), (3.6, 2.9), z_level=3.35, count_per_side=4, scale=0.90)
    # Summit gilded Shachihoko mini-finials
    sc.add_shachihoko_finial(Vector((-1.35, 0.0, mx.z - 0.12)), Vector((-1.0, 0.0, 0.0)), scale=0.68)
    sc.add_shachihoko_finial(Vector((1.35, 0.0, mx.z - 0.12)), Vector((1.0, 0.0, 0.0)), scale=0.68)
    # Glowing upper-hall windows
    for sx in (-1.2, 0.0, 1.2):
        sc.add_glowing_window(Vector((sx, -2.55, 3.85)), Vector((0, -1, 0)), width=0.52, height=0.62)
    # Clan nobori banners flanking civic courtyard
    for sx, sy, yaw in ((-4.25, -3.55, 0.35), (4.25, -3.55, 2.75), (-4.25, 3.35, -0.35), (4.25, 3.35, -2.75)):
        sc.add_clan_nobori_banner(Vector((sx, sy, 0.0)), height=2.95, flag_width=0.64, flag_height=1.70, facing_yaw=yaw)
    sc.commit()

    # 3) Dedicated glowing Chochin paper lantern mesh (triggers Godot SSS = 0.42!)
    lanterns = create_empty_mesh("TC_Chochin_Lanterns")
    sc_l = ArchSculptor(lanterns, world_space=True)
    for lx in (-2.9, -1.0, 1.0, 2.9):
        sc_l.add_chochin_lantern(Vector((lx, -3.45, 2.92)), radius=0.19, height=0.40)
    for ly in (-1.8, 1.8):
        sc_l.add_chochin_lantern(Vector((-4.35, ly, 2.85)), radius=0.17, height=0.36)
        sc_l.add_chochin_lantern(Vector((4.35, ly, 2.85)), radius=0.17, height=0.36)
    sc_l.commit()

    out_meshes = [tc_main, *komainus, lanterns]
    overrides = {"TC_Main": 1, "TC_Chochin_Lanterns": 0}
    protected = {"TC_Chochin_Lanterns"}
    for k in komainus:
        overrides[k.name] = 1  # ~12k-15k tris each after sculpting + subsurf = 24k-30k tris combined!
        protected.add(k.name)
    return out_meshes, overrides, protected


def _sculpt_shrine(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    bldg_jp_shrine (60k-75k tris, 4096x4096):
      - 3D kawara roof tiles + kagura stage carvings + torii imperial crest plaque
      - Museum-sculpted high-poly Komainu guardians (20k+ tris combined!)
      - Preserved Shrine_ChochinGlow (bright warm emission + Godot SSS!) + extra hanging lanterns
      - High-poly helical braided sacred shimenawa rope + zigzag shide paper streamers
    """
    komainus = [m for m in meshes if "komainu" in m.name.lower()]
    chochin = next((m for m in meshes if "chochin" in m.name.lower()), None)
    main_parts = [m for m in meshes if m not in komainus and m != chochin]
    shrine_main = join_static_meshes(main_parts, "Shrine_Main")
    mn, mx = _get_world_bbox([shrine_main])

    # 1) Museum-grade Komainu pair (20k+ tris combined!)
    sculpt_komainu_museum_upgrade(komainus)

    # 2) Enrich Shrine_Main with 3D kawara roof, kagura carvings, braided shimenawa & stone lanterns
    sc = ArchSculptor(shrine_main, world_space=True)
    sc.add_kawara_roof_system([shrine_main], max_tiles=260, tile_radius=0.056, eave_gold_medallions=True, min_z=1.5)
    sc.add_masugumi_brackets((0.0, -0.3), (3.1, 3.0), z_level=3.15, count_per_side=4, scale=0.82, accent_mat="AAA_VermilionLacquer")
    # Ornate braided sacred shimenawa rope across torii lintel + zigzag shide streamers
    n_rope = 16
    rope_pts = []
    rope_rads = []
    for i in range(n_rope):
        t = i / (n_rope - 1)
        x = -1.45 + t * 2.90
        sag = math.sin(t * math.pi) * 0.24
        rope_pts.append(Vector((x, -6.18, 2.54 - sag)))
        rope_rads.append(0.065 + 0.065 * math.sin(t * math.pi))
    sc.add_arch_tube(rope_pts, rope_rads, "AAA_HempRope", sides=10, ridge_amp=0.18, ridge_freq=5.0, twist=8.5)
    # Crisp folded zigzag paper shide streamers hanging from torii shimenawa
    for sx in (-0.88, -0.30, 0.30, 0.88):
        z0 = 2.34
        s_pts = [Vector((sx, -6.18, z0)), Vector((sx + 0.05, -6.18, z0 - 0.14)), Vector((sx - 0.05, -6.18, z0 - 0.28)), Vector((sx + 0.04, -6.18, z0 - 0.42))]
        sc.add_arch_ribbon(s_pts, [0.09, 0.10, 0.09, 0.07], 0.012, [Vector((1, 0, 0))] * 4, "AAA_ShidePaper", width_segs=2)
    # Gilded imperial shrine plaque (gakuzuka) on Torii center
    sc.add_beveled_box(Vector((0.0, -6.16, 2.92)), (0.44, 0.12, 0.62), "AAA_BlackLacquer", bevel=0.015)
    sc.add_beveled_box(Vector((0.0, -6.17, 2.92)), (0.34, 0.13, 0.50), "AAA_BurnishedGold", bevel=0.010)
    # Two ceremonial clan banners flanking shrine approach
    for sx, yaw in ((-3.55, 0.25), (3.55, 2.85)):
        sc.add_clan_nobori_banner(Vector((sx, -5.65, 0.0)), height=2.65, flag_width=0.56, flag_height=1.50, facing_yaw=yaw, pole_mat="AAA_VermilionLacquer")
    # Glowing sacred brazier bowls near torii pedestals
    for sx in (-1.95, 1.95):
        sc.add_stone_brazier(Vector((sx, -5.10, 0.0)), scale=0.78, fire_mat="AAA_SpiritGoldGlow")
    sc.commit()

    out_meshes = [shrine_main, *komainus]
    overrides = {"Shrine_Main": 2}
    protected = set()
    for k in komainus:
        overrides[k.name] = 1
        protected.add(k.name)

    if chochin is not None:
        set_active_and_select([chochin], active=chochin)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        sc_c = ArchSculptor(chochin, world_space=True)
        for lx in (-1.45, 1.45):
            sc_c.add_chochin_lantern(Vector((lx, -6.18, 2.75)), radius=0.16, height=0.34)
        sc_c.commit()
        out_meshes.append(chochin)
        overrides[chochin.name] = 1
        protected.add(chochin.name)

    return out_meshes, overrides, protected


def _sculpt_dojo(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    bldg_jp_dojo (48k-62k tris, 4096x4096):
      - 3D kawara roof tiles + carved timber veranda beams
      - Upgraded detailed katanakake sword racks (katana blades, tsuba guards, crimson cords)
        & heavy iron-banded tate wooden war shields
      - Clan nobori war banners (alpha=0.0!) + glowing dojo entry lanterns
    """
    racks = [m for m in meshes if "katanakake" in m.name.lower()]
    main_parts = [m for m in meshes if m not in racks]
    dojo_main = join_static_meshes(main_parts, "Dojo_Main")
    mn, mx = _get_world_bbox([dojo_main])

    sc = ArchSculptor(dojo_main, world_space=True)
    sc.add_kawara_roof_system([dojo_main], max_tiles=260, tile_radius=0.056, min_z=1.4)
    sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=1.15, inset_frac=0.90, courses=4)
    sc.add_masugumi_brackets((0.0, 0.0), (3.1, 2.9), z_level=2.95, count_per_side=4, scale=0.84)
    # Dojo lanterns flanking entry doors (emission.png!)
    for lx in (-1.55, 1.55):
        sc.add_chochin_lantern(Vector((lx, -3.45, 2.55)), radius=0.16, height=0.35)
    # Warm glowing dojo shoji windows
    for sx in (-1.8, 1.8):
        sc.add_glowing_window(Vector((sx, -2.95, 1.85)), Vector((0, -1, 0)), width=0.58, height=0.68)
    # 3 clan war banners
    for sx, sy, yaw in ((-3.55, -3.45, 0.30), (3.55, -3.45, 2.80), (3.55, 3.25, -2.70)):
        sc.add_clan_nobori_banner(Vector((sx, sy, 0.0)), height=2.85, flag_width=0.62, flag_height=1.65, facing_yaw=yaw)
    sc.commit()

    # Enhance each Katanakake rack with crisp curved katana blades, tsuba guards & banded tate shields!
    for rk in racks:
        sc_r = ArchSculptor(rk, world_space=False)
        for tier_i, kz in enumerate((0.46, 0.64, 0.80)):
            # Curved katana blade + lacquered saya + brass tsuba + crimson wrapped tsuka
            b_pts = [
                Vector((-0.56, 0.04, kz)),
                Vector((-0.18, 0.04, kz - 0.015)),
                Vector((0.20, 0.04, kz - 0.008)),
                Vector((0.56, 0.04, kz + 0.025)),
            ]
            sc_r.add_arch_tube(b_pts, [0.020, 0.022, 0.021, 0.010], "AAA_TamahaganeSteel" if tier_i == 2 else "AAA_BlackLacquer", sides=8, flatten=0.38)
            # Brass tsuba handguard ring
            sc_r.add_arch_torus(Vector((-0.34, 0.04, kz - 0.008)), Vector((1, 0, 0)), 0.042, 0.010, "AAA_BurnishedGold", major_segs=12, minor_segs=5)
            # Wrapped hilt
            sc_r.add_arch_tube([Vector((-0.58, 0.04, kz)), Vector((-0.35, 0.04, kz - 0.008))], [0.022, 0.022], "AAA_VermilionLacquer", sides=8, ridge_amp=0.14, ridge_freq=6.0)
        # Heavy banded tate standing war shield beside rack
        sc_r.add_beveled_box(Vector((0.78, -0.04, 0.56)), (0.48, 0.06, 1.12), "AAA_DarkCedar", rot_euler=(0.14, 0.0, -0.18), bevel=0.012)
        for bz in (0.24, 0.56, 0.88):
            sc_r.add_beveled_box(Vector((0.78, -0.075, bz)), (0.50, 0.03, 0.065), "AAA_ForgedIron", rot_euler=(0.14, 0.0, -0.18), bevel=0.006)
        sc_r.commit()

    out_meshes = [dojo_main, *racks]
    overrides = {"Dojo_Main": 1}
    protected = set()
    for rk in racks:
        overrides[rk.name] = 1
        protected.add(rk.name)
    return out_meshes, overrides, protected


def _sculpt_hero_altar(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    bldg_jp_hero_altar (46k-60k tris, 4096x4096):
      - Sculpted multi-tier carved granite altar dais + interlocking ishigaki blocks
      - Glowing celestial cyan-gold spirit runes & hovering engraved sacred mandala ring (emission.png!)
      - 4 carved stone & bronze braziers with sacred spirit flames (emission.png!)
      - Fluted vermilion-gold ceremonial pillars + 3D kawara shrine roof tiles + clan banners
    """
    altar = join_static_meshes(meshes, "HeroAltar_Main")
    mn, mx = _get_world_bbox([altar])
    sc = ArchSculptor(altar, world_space=True)

    sc.add_kawara_roof_system([altar], max_tiles=180, tile_radius=0.052, eave_gold_medallions=True, min_z=1.8)
    sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=1.25, inset_frac=0.92, courses=4, mat_name="AAA_CarvedGranite")

    # Carved octagonal granite altar pedestal centerpiece
    sc.add_cylinder(Vector((0, 0, 0.35)), Vector((0, 0, 1.38)), 1.05, 0.82, "AAA_CarvedGranite", sides=8, segs=3)
    sc.add_arch_torus(Vector((0, 0, 1.38)), Vector((0, 0, 1)), 0.84, 0.075, "AAA_BurnishedGold", major_segs=24, minor_segs=8)

    # Glowing celestial spirit rune ring & carved glowing floor sigils (bright in emission.png!)
    sc.add_arch_torus(Vector((0, 0, 2.55)), Vector((0, 1, 0)), 0.92, 0.055, "AAA_SpiritRuneGlow", major_segs=32, minor_segs=8, wave_amp=0.035, wave_freq=12)
    sc.add_arch_torus(Vector((0, 0, 2.55)), Vector((0, 1, 0)), 1.18, 0.035, "AAA_SpiritGoldGlow", major_segs=32, minor_segs=6)
    sc.add_arch_orb(Vector((0, 0, 2.55)), 0.30, "AAA_SpiritRuneGlow", segs=16, rings=12, fluting=0.14)
    # 8 floating carved spirit rune tablets ringing the celestial mandala
    for ri in range(8):
        ang = 2.0 * math.pi * ri / 8.0
        rx, rz = math.cos(ang) * 1.18, 2.55 + math.sin(ang) * 1.18
        sc.add_beveled_box(Vector((rx, 0.0, rz)), (0.18, 0.06, 0.30), "AAA_SpiritGoldGlow", rot_euler=(0.0, -ang, 0.0), bevel=0.012)
        # Carved glowing ground-dais rune bars
        gx, gy = math.cos(ang) * 1.65, math.sin(ang) * 1.65
        sc.add_beveled_box(Vector((gx, gy, 0.38)), (0.48, 0.14, 0.05), "AAA_SpiritRuneGlow", rot_euler=(0.0, 0.0, ang), bevel=0.008)

    # 4 Fluted ceremonial corner pillars + 4 glowing stone spirit braziers
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            # Fluted ceremonial pillar with gold lotus capital
            p_base = Vector((sx * 2.15, sy * 2.15, 0.25))
            sc.add_cylinder(p_base, p_base + Vector((0, 0, 3.15)), 0.21, 0.17, "AAA_VermilionLacquer", sides=12, segs=3, ridge_amp=0.08, ridge_freq=12.0)
            sc.add_arch_torus(p_base + Vector((0, 0, 0.12)), Vector((0, 0, 1)), 0.26, 0.065, "AAA_CarvedGranite", major_segs=14, minor_segs=6)
            sc.add_arch_torus(p_base + Vector((0, 0, 3.05)), Vector((0, 0, 1)), 0.22, 0.055, "AAA_BurnishedGold", major_segs=14, minor_segs=6)
            # Corner stone brazier with bright golden-celestial fire
            sc.add_stone_brazier(Vector((sx * 2.85, sy * 2.85, 0.0)), scale=0.88, fire_mat="AAA_SpiritGoldGlow")

    # 2 Heroic clan banners flanking front approach (alpha=0.0!)
    for sx, yaw in ((-2.45, 0.28), (2.45, 2.86)):
        sc.add_clan_nobori_banner(Vector((sx, -3.35, 0.0)), height=2.75, flag_width=0.58, flag_height=1.55, facing_yaw=yaw, pole_mat="AAA_VermilionLacquer")

    sc.commit()
    return [altar], {"HeroAltar_Main": 2}, set()


def _sculpt_demon_barracks(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    bldg_jp_demon_barracks (50k-65k tris, 4096x4096):
      - Horned jagged obsidian war-gate with dramatically enlarged curved fluted oni horns
      - 3D obsidian kawara roof tiles + jagged iron ridge spikes
      - Glowing volcanic hellfire braziers, crimson portal runes & cursed talismans (emission.png!)
      - Preserved DemonBarracks_ChochinGlow (bright cursed lanterns + Godot SSS!)
      - Spiked black-iron war palisade & chains + clan war banners
    """
    chochin = next((m for m in meshes if "chochin" in m.name.lower()), None)
    main_parts = [m for m in meshes if m != chochin]
    demon_main = join_static_meshes(main_parts, "DemonBarracks_Main")
    mn, mx = _get_world_bbox([demon_main])

    sc = ArchSculptor(demon_main, world_space=True)
    # 1) 3D Obsidian kawara tiles + jagged iron ridge spikes
    sc.add_kawara_roof_system(
        [demon_main], max_tiles=220, tile_radius=0.060,
        tile_mat="AAA_ObsidianKawara", ridge_mat="AAA_ForgedIron", min_z=3.6,
    )
    # 2) Jagged volcanic obsidian cornerstones
    sc.add_ishigaki_cornerstones(mn, mx, z_bot=0.0, z_top=1.75, inset_frac=0.94, courses=5, mat_name="AAA_ObsidianKawara")
    # 3) Dramatic colossal curved fluted Oni war horns crowning the gatehouse roof
    for sgn in (-1.0, 1.0):
        h_pts = [
            Vector((sgn * 1.45, -0.15, 7.20)),
            Vector((sgn * 2.15, -0.35, 7.85)),
            Vector((sgn * 2.55, -0.45, 8.65)),
            Vector((sgn * 2.25, -0.25, 9.35)),
            Vector((sgn * 1.75, 0.05, 9.75)),
        ]
        sc.add_arch_tube(h_pts, [0.34, 0.27, 0.19, 0.11, 0.025], "AAA_OniIvory", sides=10, ridge_amp=0.16, ridge_freq=6.0, twist=3.2 * sgn)
        # Iron collar band + glowing demonic rune ring around horn base
        sc.add_arch_torus(h_pts[0] + Vector((sgn * 0.2, 0, 0.15)), Vector((sgn * 0.6, 0, 0.8)), 0.38, 0.06, "AAA_ForgedIron", major_segs=16, minor_segs=6)
        # Flanking roof-eave curved iron war-tusks
        e_pts = [
            Vector((sgn * 3.65, -3.55, 4.35)),
            Vector((sgn * 4.10, -4.05, 4.75)),
            Vector((sgn * 4.25, -4.20, 5.45)),
        ]
        sc.add_arch_tube(e_pts, [0.16, 0.10, 0.02], "AAA_ForgedIron", sides=8, ridge_amp=0.12, ridge_freq=4.0)

    # 4) Glowing volcanic hellfire braziers + glowing demonic runes framing the war-gate portal (emission.png!)
    for sx in (-2.65, 2.65):
        sc.add_stone_brazier(Vector((sx, -3.95, 0.0)), scale=1.08, stone_mat="AAA_ObsidianKawara", bowl_mat="AAA_ForgedIron", fire_mat="AAA_HellfireGlow")
    # Glowing carved demonic rune pillars & volcanic magma portal arch
    for ri in range(7):
        ang = math.pi * (0.12 + 0.76 * ri / 6.0)
        rx = math.cos(ang) * 1.48
        rz = 2.05 + math.sin(ang) * 1.85
        sc.add_beveled_box(Vector((rx, -2.95, rz)), (0.20, 0.10, 0.34), "AAA_DemonRuneGlow", rot_euler=(0.0, ang - math.pi * 0.5, 0.0), bevel=0.012)
    # Spiked black-iron war fence / teeth along base flanks
    for sgn in (-1.0, 1.0):
        for si in range(5):
            px = sgn * (1.75 + si * 0.46)
            sc.add_cylinder(Vector((px, -3.85, 0.15)), Vector((px, -3.98, 1.55 + (si % 2) * 0.25)), 0.065, 0.012, "AAA_ForgedIron", sides=6, segs=2)
    # Two tattered clan war banners (alpha=0.0!)
    for sx, yaw in ((-3.85, 0.22), (3.85, 2.92)):
        sc.add_clan_nobori_banner(Vector((sx, -3.45, 0.0)), height=3.15, flag_width=0.66, flag_height=1.75, facing_yaw=yaw)
    sc.commit()

    out_meshes = [demon_main]
    overrides = {"DemonBarracks_Main": 1}
    protected = set()
    if chochin is not None:
        set_active_and_select([chochin], active=chochin)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        sc_c = ArchSculptor(chochin, world_space=True)
        for lx in (-2.05, 2.05):
            sc_c.add_chochin_lantern(Vector((lx, -3.45, 4.15)), radius=0.19, height=0.40, glow_mat="AAA_HellfireGlow")
        sc_c.commit()
        out_meshes.append(chochin)
        overrides[chochin.name] = 1
        protected.add(chochin.name)
    return out_meshes, overrides, protected


def _sculpt_gate(meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str], dict[str, Vector]]:
    """
    bldg_jp_gate (46k-60k tris, 4096x4096):
      CRITICAL CONTRACT:
      - Preserve separate articulated door meshes GateDoor_L & GateDoor_R with exact
        hinge pivot origins (-1.55, 0, 0) and (1.55, 0, 0) so Godot rotating rotation.y = +-1.32
        swings ALL 4 LODs cleanly!
      - 3D kawara gatehouse roof tiles + gilded shachihoko finials + ishigaki stone towers
      - Reinforced heavy iron hinge straps, domed iron boss studs (byo) & bronze door pull rings
        sculpted directly on GateDoor_L and GateDoor_R in exact hinge-local coordinates!
      - Glowing gatehouse chochin lanterns (emission.png) + clan nobori war banners (alpha=0.0!)
    """
    gate_struct = next(m for m in meshes if "structure" in m.name.lower())
    door_l = next(m for m in meshes if m.name == "GateDoor_L")
    door_r = next(m for m in meshes if m.name == "GateDoor_R")

    # Record exact original hinge pivot locations BEFORE anything touches them!
    piv_l = door_l.location.copy()
    piv_r = door_r.location.copy()
    pivot_parents = {"GateDoor_L": piv_l, "GateDoor_R": piv_r}

    # 1) Sculpt Gate_Structure (kawara roof, ishigaki tower cornerstones, masugumi, lanterns, banners)
    set_active_and_select([gate_struct], active=gate_struct)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mn, mx = _get_world_bbox([gate_struct])
    sc = ArchSculptor(gate_struct, world_space=True)
    sc.add_kawara_roof_system([gate_struct], max_tiles=220, tile_radius=0.055, eave_gold_medallions=True, min_z=3.0)
    sc.add_ishigaki_cornerstones(mn, mx, z_bot=0.0, z_top=2.45, inset_frac=0.95, courses=6)
    sc.add_masugumi_brackets((0.0, 0.0), (2.75, 1.25), z_level=4.35, count_per_side=4, scale=0.78)
    # Twin gilded Shachihoko crowning gatehouse roof ridge
    sc.add_shachihoko_finial(Vector((-1.95, 0.0, mx.z - 0.14)), Vector((-1.0, 0.0, 0.0)), scale=0.76)
    sc.add_shachihoko_finial(Vector((1.95, 0.0, mx.z - 0.14)), Vector((1.0, 0.0, 0.0)), scale=0.76)
    # Glowing gatehouse watch-lanterns (front & rear sides, bright in emission.png!)
    for sx in (-2.05, 2.05):
        for sy in (-1.45, 1.45):
            sc.add_chochin_lantern(Vector((sx, sy, 3.65)), radius=0.16, height=0.35)
    # Guardhouse glowing upper windows
    for sx in (-0.75, 0.75):
        for n_dir in (Vector((0, -1, 0)), Vector((0, 1, 0))):
            sc.add_glowing_window(Vector((sx, n_dir.y * 1.02, 4.75)), n_dir, width=0.46, height=0.48)
    # Flanking clan banners on gatehouse bastions (alpha=0.0!)
    for sx, yaw in ((-2.85, 0.25), (2.85, 2.88)):
        sc.add_clan_nobori_banner(Vector((sx, -1.45, 0.0)), height=2.90, flag_width=0.58, flag_height=1.55, facing_yaw=yaw)
    sc.commit()

    # 2) Sculpt heavy iron hinge straps, rows of domed byo iron studs & bronze kanagu pull rings
    #    on BOTH GateDoor_L (local x in 0..+1.55) and GateDoor_R (local x in -1.55..0) in LOCAL space!
    for door_obj, sgn in ((door_l, 1.0), (door_r, -1.0)):
        sc_d = ArchSculptor(door_obj, world_space=False)
        # 3 heavy forged iron horizontal reinforcement straps (front & back!)
        for bz in (0.62, 1.56, 2.52):
            for fy in (-0.135, 0.135):
                sc_d.add_beveled_box(Vector((sgn * 0.76, fy, bz)), (1.46, 0.04, 0.15), "AAA_ForgedIron", bevel=0.008)
                # 5 domed iron boss studs (byo) along each strap
                for bi in range(5):
                    bx = sgn * (0.16 + bi * 0.30)
                    sc_d.add_arch_orb(Vector((bx, fy + (0.025 if fy > 0 else -0.025), bz)), 0.044, "AAA_BronzeGold" if bi in (0, 4) else "AAA_ForgedIron", segs=10, rings=6)
        # Heavy forged iron vertical hinge knuckles right at x=0
        for hz in (0.62, 1.56, 2.52):
            sc_d.add_cylinder(Vector((0.0, 0.0, hz - 0.14)), Vector((0.0, 0.0, hz + 0.14)), 0.085, 0.085, "AAA_ForgedIron", sides=10, segs=1)
        # Ornate bronze pull rings (kanagu) near center meeting stile (front & back)
        ring_x = sgn * 1.24
        for fy in (-0.17, 0.17):
            sc_d.add_arch_orb(Vector((ring_x, fy * 0.88, 1.56)), 0.095, "AAA_BronzeGold", segs=12, rings=8, fluting=0.14)
            sc_d.add_arch_torus(Vector((ring_x, fy * 1.15, 1.44)), Vector((0, 1, 0)), 0.115, 0.022, "AAA_BurnishedGold", major_segs=16, minor_segs=6)
        sc_d.commit()

    out_meshes = [gate_struct, door_l, door_r]
    overrides = {"Gate_Structure": 1, "GateDoor_L": 1, "GateDoor_R": 1}
    protected = {"GateDoor_L", "GateDoor_R"}
    return out_meshes, overrides, protected, pivot_parents


def _sculpt_secondary_or_module(asset_name: str, meshes: list[bpy.types.Object]) -> tuple[list[bpy.types.Object], dict[str, int], set[str]]:
    """
    Bespoke AAA architectural sculpting for all 15 Secondary Buildings & Era Modules!
    """
    spec = ASSET_SPECS[asset_name]

    # Preserve water_wheel as separate mesh on bldg_jp_forge!
    water_wheel = None
    if asset_name == "bldg_jp_forge":
        water_wheel = next((m for m in meshes if "wheel" in m.name.lower()), None)
        main_parts = [m for m in meshes if m != water_wheel]
    else:
        main_parts = list(meshes)

    clean_main_name = {
        "bldg_jp_house": "House_Main",
        "bldg_jp_archery": "Archery_Main",
        "bldg_jp_stable": "Stable_Main",
        "bldg_jp_forge": "Forge_Main",
        "bldg_jp_market": "Market_Main",
        "bldg_jp_mill": "Mill_Main",
        "bldg_jp_lumber": "Lumber_Main",
        "bldg_jp_mining": "Mining_Main",
        "bldg_jp_farm": "Farm_Paddy",
        "bldg_jp_tower": "Tower_Main",
        "bldg_jp_wall": "Wall_Main",
        "era3_pagoda_tier": "Era3_Pagoda_Tier",
        "era4_tenshu_crown": "Era4_Tenshu_Crown",
        "era_forge_tatara": "Era_Forge_Tatara",
        "bldg_scaffolding": "Scaffolding_Main",
    }[asset_name]

    main_obj = join_static_meshes(main_parts, clean_main_name)
    mn, mx = _get_world_bbox([main_obj])
    cx, cy = 0.5 * (mn.x + mx.x), 0.5 * (mn.y + mx.y)
    sc = ArchSculptor(main_obj, world_space=True)

    # Automatic mesh-conforming 3D kawara roof tiles on every roofed building/module
    if spec["kawara_max"] > 0:
        is_gold_eave = asset_name in ("era3_pagoda_tier", "era4_tenshu_crown", "bldg_jp_tower")
        min_rz = 0.8 if asset_name.startswith("era") else 1.2
        sc.add_kawara_roof_system(
            [main_obj], max_tiles=spec["kawara_max"],
            tile_radius=0.044 if asset_name.startswith("era") else 0.052,
            eave_gold_medallions=is_gold_eave, min_z=min_rz,
        )

    # --- Per-Asset Bespoke Architectural Sculpting ---
    if asset_name == "bldg_jp_house":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=0.72, inset_frac=0.86, courses=3)
        # Warm glowing shoji doorway & side windows (emission.png!)
        sc.add_glowing_window(Vector((cx, mn.y + 0.55, 1.35)), Vector((0, -1, 0)), width=0.68, height=0.82)
        sc.add_glowing_window(Vector((mx.x - 0.55, cy, 1.35)), Vector((1, 0, 0)), width=0.58, height=0.68)
        # Hanging team-colored clan noren split entrance curtain (alpha=0.0!)
        for ni in (-0.34, 0.0, 0.34):
            n_pts = [Vector((cx + ni, mn.y + 0.32, 1.98 - k * 0.22)) + Vector((0, -0.04 * math.sin(k * 1.1), 0)) for k in range(4)]
            sc.add_arch_ribbon(n_pts, [0.28] * 4, 0.016, [Vector((1, 0, 0))] * 4, "AAA_TeamNoren", width_segs=3)
        sc.add_chochin_lantern(Vector((cx - 0.95, mn.y + 0.22, 2.08)), radius=0.14, height=0.30)

    elif asset_name == "bldg_jp_archery":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=0.95, inset_frac=0.88, courses=3)
        # 3 Traditional coiled straw mato archery targets on wooden stands with embedded arrows!
        for ti, tx in enumerate((-2.15, 0.0, 2.15)):
            t_base = Vector((tx, mn.y + 0.55, 0.0))
            sc.add_cylinder(t_base, t_base + Vector((0, 0, 1.12)), 0.05, 0.04, "AAA_WarmTimber", sides=6, segs=1)
            t_center = t_base + Vector((0, 0, 1.25))
            sc.add_arch_torus(t_center, Vector((0, -1, 0)), 0.38, 0.08, "AAA_StrawThatch", major_segs=18, minor_segs=6)
            sc.add_arch_torus(t_center + Vector((0, -0.04, 0)), Vector((0, -1, 0)), 0.22, 0.045, "AAA_ShidePaper", major_segs=16, minor_segs=5)
            sc.add_arch_orb(t_center + Vector((0, -0.05, 0)), 0.11, "AAA_VermilionLacquer", segs=10, rings=6)
            # 2 embedded arrows stuck in target bullseye!
            for ai in (-1, 1):
                a0 = t_center + Vector((ai * 0.06, -0.05, ai * 0.05))
                a1 = a0 + Vector((ai * 0.04, -0.58, 0.08))
                sc.add_cylinder(a0, a1, 0.012, 0.010, "AAA_Bamboo", sides=6, segs=1)
        for sx, yaw in ((-3.85, 0.25), (3.85, 2.88)):
            sc.add_clan_nobori_banner(Vector((sx, mn.y + 0.45, 0.0)), height=2.65, flag_width=0.56, flag_height=1.50, facing_yaw=yaw)

    elif asset_name == "bldg_jp_stable":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=0.82, inset_frac=0.88, courses=3)
        # Carved timber stall fence rails + wooden feed trough + golden hay bales
        for sx in (-1.65, 0.0, 1.65):
            sc.add_cylinder(Vector((sx, mn.y + 0.25, 0.0)), Vector((sx, mn.y + 0.25, 1.15)), 0.075, 0.068, "AAA_DarkCedar", sides=8, segs=1)
        for rz in (0.45, 0.92):
            sc.add_beveled_box(Vector((0.0, mn.y + 0.25, rz)), (3.4, 0.08, 0.10), "AAA_WarmTimber", bevel=0.012)
        sc.add_beveled_box(Vector((-1.25, mn.y + 0.55, 0.34)), (1.15, 0.44, 0.36), "AAA_DarkCedar", bevel=0.02, taper_top=1.12)
        sc.add_arch_orb(Vector((-1.25, mn.y + 0.55, 0.52)), 0.34, "AAA_StrawThatch", segs=12, rings=8, fluting=0.14)
        sc.add_beveled_box(Vector((1.45, mn.y + 0.58, 0.32)), (0.85, 0.58, 0.52), "AAA_StrawThatch", bevel=0.05)
        sc.add_clan_nobori_banner(Vector((mx.x - 0.25, mn.y + 0.35, 0.0)), height=2.55, flag_width=0.54, flag_height=1.42, facing_yaw=2.75)

    elif asset_name == "bldg_jp_forge":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=1.10, inset_frac=0.88, courses=4)
        # Blazing glowing stone forge hearth + coal ember bed + anvil & glowing hot katana blade (emission.png!)
        hearth_pos = Vector((-0.65, -2.15, 0.0))
        sc.add_beveled_box(hearth_pos + Vector((0, 0, 0.55)), (1.75, 1.45, 1.10), "AAA_IshigakiStone", bevel=0.04, taper_top=0.92)
        # Glowing molten hearth fire core & leaping forge flames!
        sc.add_arch_orb(hearth_pos + Vector((0, -0.35, 1.12)), 0.48, "AAA_ForgeEmberGlow", segs=14, rings=10, fluting=0.16)
        for fi in range(6):
            ang = 2.0 * math.pi * fi / 6.0
            fp0 = hearth_pos + Vector((math.cos(ang) * 0.20, -0.35 + math.sin(ang) * 0.16, 1.18))
            fp1 = fp0 + Vector((math.cos(ang) * 0.05, 0.0, 0.52 if fi % 2 == 0 else 0.36))
            sc.add_arch_tube([fp0, fp0.lerp(fp1, 0.55), fp1], [0.12, 0.07, 0.015], "AAA_ForgeEmberGlow", sides=6)
        # Forged iron smithy anvil on cedar stump + glowing hot steel bar
        stump = Vector((1.15, -2.55, 0.0))
        sc.add_cylinder(stump, stump + Vector((0, 0, 0.58)), 0.32, 0.29, "AAA_DarkCedar", sides=10, segs=1)
        sc.add_beveled_box(stump + Vector((0, 0, 0.72)), (0.64, 0.28, 0.24), "AAA_ForgedIron", bevel=0.025)
        sc.add_beveled_box(stump + Vector((0, 0, 0.87)), (0.58, 0.07, 0.03), "AAA_ForgeEmberGlow", bevel=0.005)
        sc.add_clan_nobori_banner(Vector((-3.45, -3.15, 0.0)), height=2.70, flag_width=0.56, flag_height=1.50, facing_yaw=0.30)

        if water_wheel is not None:
            set_active_and_select([water_wheel], active=water_wheel)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            wmn, wmx = _get_world_bbox([water_wheel])
            wc = 0.5 * (wmn + wmx)
            wr = 0.42 * max(wmx.y - wmn.y, wmx.z - wmn.z)
            sc_w = ArchSculptor(water_wheel, world_space=True)
            sc_w.add_arch_torus(wc, Vector((1, 0, 0)), wr, 0.06, "AAA_DarkCedar", major_segs=20, minor_segs=6)
            for pi in range(10):
                ang = 2.0 * math.pi * pi / 10.0
                p = wc + Vector((0.0, math.cos(ang) * wr, math.sin(ang) * wr))
                sc_w.add_beveled_box(p, (0.48, 0.24, 0.05), "AAA_WarmTimber", rot_euler=(ang, 0.0, 0.0), bevel=0.008)
            sc_w.commit()

    elif asset_name == "bldg_jp_market":
        # Vibrant team-colored merchant awning (alpha=0.0!), sake barrels, rice straw sacks & warm stall lanterns
        sc.add_arch_ribbon(
            [Vector((-2.6 + i * 1.04, -3.35, 2.38)) for i in range(6)],
            [0.85] * 6, 0.03, [Vector((0, 1, 0.35))] * 6, "AAA_TeamNoren", width_segs=4, wave_amp=0.025,
        )
        for sx in (-2.4, -0.8, 0.8, 2.4):
            sc.add_chochin_lantern(Vector((sx, -3.55, 2.28)), radius=0.15, height=0.32)
        # Stacked tawara rice sacks & cedar sake barrels
        for bi, bp in enumerate(((-2.5, -2.5), (-1.9, -2.6), (2.2, -2.5), (2.7, -2.2))):
            sc.add_cylinder(Vector((bp[0], bp[1], 0.0)), Vector((bp[0], bp[1], 0.72)), 0.28, 0.26, "AAA_WarmTimber" if bi % 2 == 0 else "AAA_StrawThatch", sides=10, segs=2)
            sc.add_arch_torus(Vector((bp[0], bp[1], 0.22)), Vector((0, 0, 1)), 0.28, 0.024, "AAA_HempRope", major_segs=14, minor_segs=5)
            sc.add_arch_torus(Vector((bp[0], bp[1], 0.52)), Vector((0, 0, 1)), 0.27, 0.024, "AAA_HempRope", major_segs=14, minor_segs=5)
        sc.add_clan_nobori_banner(Vector((-3.65, -3.55, 0.0)), height=2.65, flag_width=0.58, flag_height=1.52, facing_yaw=0.30)

    elif asset_name == "bldg_jp_mill":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=0.85, inset_frac=0.86, courses=3)
        # Carved circular granite millstones + stacked grain sacks + warm mill lantern
        for mi, mp in enumerate(((-2.15, -2.65, 0.14), (-2.15, -2.65, 0.42), (-1.25, -2.75, 0.14))):
            sc.add_cylinder(Vector((mp[0], mp[1], mp[2] - 0.14)), Vector((mp[0], mp[1], mp[2] + 0.14)), 0.44, 0.44, "AAA_CarvedGranite", sides=16, segs=1, ridge_amp=0.04, ridge_freq=16.0)
        for gx, gy in ((1.65, -2.55), (2.25, -2.35), (1.95, -2.05)):
            sc.add_arch_orb(Vector((gx, gy, 0.28)), 0.34, "AAA_StrawThatch", segs=10, rings=8, fluting=0.10)
        sc.add_chochin_lantern(Vector((0.0, -3.15, 2.35)), radius=0.16, height=0.34)
        sc.add_glowing_window(Vector((0.0, -2.45, 1.55)), Vector((0, -1, 0)), width=0.56, height=0.64)

    elif asset_name == "bldg_jp_lumber":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=0.82, inset_frac=0.86, courses=3)
        # Stacked rough-bark cedar logs on sawhorse + iron lumber axe
        for row_i, n_logs in enumerate((4, 3, 2)):
            for li in range(n_logs):
                lx = -2.25 + (li - (n_logs - 1) * 0.5) * 0.34
                lz = 0.18 + row_i * 0.29
                sc.add_cylinder(Vector((lx, -3.65, lz)), Vector((lx, -1.65, lz)), 0.15, 0.14, "AAA_DarkCedar", sides=10, segs=3, ridge_amp=0.06, ridge_freq=8.0)
        # Chopping block + embedded steel woodcutter axe
        sc.add_cylinder(Vector((1.65, -2.95, 0.0)), Vector((1.65, -2.95, 0.62)), 0.34, 0.32, "AAA_WarmTimber", sides=10, segs=1)
        sc.add_cylinder(Vector((1.65, -2.95, 0.68)), Vector((1.95, -3.15, 1.38)), 0.030, 0.024, "AAA_WarmTimber", sides=6, segs=1)
        sc.add_beveled_box(Vector((1.64, -2.95, 0.70)), (0.24, 0.05, 0.18), "AAA_TamahaganeSteel", rot_euler=(0.0, 0.4, 0.3), bevel=0.008)
        sc.add_clan_nobori_banner(Vector((2.15, -3.55, 0.0)), height=2.60, flag_width=0.54, flag_height=1.45, facing_yaw=2.75)

    elif asset_name == "bldg_jp_mining":
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.1, z_top=0.95, inset_frac=0.88, courses=3)
        # Chunky faceted ore boulders inlaid with gleaming metallic gold & iron crystal veins!
        for bx, by, br, vein_m in ((-2.35, -2.85, 0.58, "AAA_GoldOre"), (-1.55, -3.15, 0.44, "AAA_IronOre"), (2.45, -2.75, 0.55, "AAA_GoldOre"), (1.85, -3.20, 0.40, "AAA_IronOre")):
            sc.add_arch_orb(Vector((bx, by, br * 0.68)), br, "AAA_IshigakiStone", segs=10, rings=7, fluting=0.22)
            for ci in range(4):
                ang = ci * 1.57 + bx
                c0 = Vector((bx + math.cos(ang) * br * 0.45, by + math.sin(ang) * br * 0.45, br * 0.85))
                sc.add_beveled_box(c0, (0.22, 0.22, 0.34), vein_m, rot_euler=(0.35 * math.cos(ang), 0.35 * math.sin(ang), ang), bevel=0.025, taper_top=0.55)
        sc.add_chochin_lantern(Vector((0.0, -3.25, 2.35)), radius=0.16, height=0.34)
        sc.add_clan_nobori_banner(Vector((-3.35, -3.35, 0.0)), height=2.65, flag_width=0.56, flag_height=1.50, facing_yaw=0.35)

    elif asset_name == "bldg_jp_tower":
        # Tall Sengoku watchtower with massive ishigaki stone base, arrow slits, watchfire & banners
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.2, z_top=2.85, inset_frac=0.95, courses=7)
        sc.add_masugumi_brackets((0.0, 0.0), (1.32, 1.32), z_level=6.85, count_per_side=3, scale=0.78)
        sc.add_shachihoko_finial(Vector((-0.55, 0.0, mx.z - 0.15)), Vector((-1.0, 0.0, 0.0)), scale=0.62)
        sc.add_shachihoko_finial(Vector((0.55, 0.0, mx.z - 0.15)), Vector((1.0, 0.0, 0.0)), scale=0.62)
        for n_dir in (Vector((0, -1, 0)), Vector((0, 1, 0)), Vector((-1, 0, 0)), Vector((1, 0, 0))):
            sc.add_glowing_window(Vector((n_dir.x * 1.12, n_dir.y * 1.12, 7.65)), n_dir, width=0.50, height=0.56)
        sc.add_stone_brazier(Vector((0.0, -1.95, 0.0)), scale=0.82, fire_mat="AAA_ForgeEmberGlow")
        for sx, yaw in ((-1.55, 0.35), (1.55, 2.80)):
            sc.add_clan_nobori_banner(Vector((sx, -1.75, 0.0)), height=2.80, flag_width=0.54, flag_height=1.45, facing_yaw=yaw)

    elif asset_name == "bldg_jp_farm":
        # Lush sculpted 3D irrigated rice paddy: timber bund stakes, graceful arching rice clusters & bamboo water chute!
        for sx in (-2.2, 2.2):
            for yi in range(7):
                py = -2.1 + yi * 0.70
                sc.add_cylinder(Vector((sx, py, 0.0)), Vector((sx, py, 0.42)), 0.055, 0.045, "AAA_DarkCedar", sides=6, segs=1)
        # 5x5 grid of lush arching 3D rice shoot sheaves with golden drooping grain heads!
        for gx in range(5):
            for gy in range(5):
                rx = -1.65 + gx * 0.82
                ry = -1.65 + gy * 0.82
                for stalk_i in range(5):
                    ang = (2.0 * math.pi * stalk_i / 5.0) + (gx * 0.7 + gy * 1.1)
                    s0 = Vector((rx + math.cos(ang) * 0.06, ry + math.sin(ang) * 0.06, 0.08))
                    s1 = s0 + Vector((math.cos(ang) * 0.10, math.sin(ang) * 0.10, 0.34))
                    s2 = s1 + Vector((math.cos(ang) * 0.14, math.sin(ang) * 0.14, 0.22))
                    s3 = s2 + Vector((math.cos(ang) * 0.12, math.sin(ang) * 0.12, -0.05))
                    sc.add_arch_tube([s0, s1, s2], [0.022, 0.018, 0.012], "AAA_RiceStalk", sides=5)
                    sc.add_arch_tube([s2, s3], [0.024, 0.014], "AAA_RiceGoldGrain", sides=5)
        # Bamboo shishi-odoshi irrigation chute with internode rings
        sc.add_cylinder(Vector((-2.65, 0.0, 0.58)), Vector((-1.85, 0.0, 0.36)), 0.085, 0.075, "AAA_Bamboo", sides=10, segs=3)
        for t_ring in (0.25, 0.55, 0.85):
            rp = Vector((-2.65, 0.0, 0.58)).lerp(Vector((-1.85, 0.0, 0.36)), t_ring)
            sc.add_arch_torus(rp, Vector((0.80, 0.0, -0.22)), 0.088, 0.016, "AAA_HempRope", major_segs=10, minor_segs=5)

    elif asset_name == "bldg_jp_wall":
        # Heavy battered ishigaki wall masonry + crenellated shikkui parapet & wooden wall-walk corbels
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=-0.2, z_top=2.60, inset_frac=0.96, courses=6)
        for xi in range(9):
            wx = -6.4 + xi * 1.60
            for sy in (-1.0, 1.0):
                sc.add_beveled_box(Vector((wx, sy * 1.15, 1.25)), (1.15, 0.42, 0.55), "AAA_IshigakiStone", bevel=0.04, taper_top=0.92)
                sc.add_beveled_box(Vector((wx, sy * 1.02, 2.45)), (0.34, 0.28, 0.18), "AAA_DarkCedar", bevel=0.015)

    elif asset_name == "era3_pagoda_tier":
        # Ornate Era 3 pagoda tier: carved vermilion-gold masugumi brackets + 4 hanging corner wind-chime bells (furin)!
        sc.add_masugumi_brackets((0.0, 0.0), (1.18, 1.08), z_level=1.08, count_per_side=3, scale=0.62, accent_mat="AAA_BurnishedGold")
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                eave_tip = Vector((sx * 1.56, sy * 1.44, 1.24))
                # Hanging bronze pagoda wind-bell (futaku) + paper wind-catcher
                sc.add_cylinder(eave_tip, eave_tip - Vector((0, 0, 0.16)), 0.014, 0.014, "AAA_BurnishedGold", sides=6, segs=1)
                sc.add_cylinder(eave_tip - Vector((0, 0, 0.14)), eave_tip - Vector((0, 0, 0.34)), 0.045, 0.088, "AAA_BronzeGold", sides=10, segs=2)
                sc.add_beveled_box(eave_tip - Vector((0, 0, 0.46)), (0.07, 0.015, 0.20), "AAA_VermilionLacquer", bevel=0.003)

    elif asset_name == "era4_tenshu_crown":
        # Opulent Era 4 Imperial Tenshu Crown: gilded karahafu undulating gable + gilded shachihoko + warm imperial lattice glow!
        sc.add_masugumi_brackets((0.0, 0.0), (1.28, 1.18), z_level=1.42, count_per_side=3, scale=0.64, accent_mat="AAA_BurnishedGold")
        # Undulating gilded karahafu imperial gable bargeboard (front & back!)
        for sy in (-1.0, 1.0):
            kh_pts = []
            for ki in range(11):
                u = (ki / 10.0) * 2.0 - 1.0
                arch = math.cos(u * math.pi * 0.5) ** 1.4 * 0.58 - 0.14 * math.cos(u * math.pi * 1.5)
                kh_pts.append(Vector((u * 1.45, sy * 1.38, 1.75 + arch)))
            sc.add_arch_tube(kh_pts, [0.068] * 11, "AAA_BurnishedGold", sides=8, flatten=0.72)
            # Imperial glowing lattice window under karahafu
            sc.add_glowing_window(Vector((0.0, sy * 1.15, 1.12)), Vector((0, sy, 0)), width=0.68, height=0.58, glow_mat="AAA_WarmWindowGlow")
        # Twin museum-grade gilded Shachihoko crowning the Tenshu summit!
        sc.add_shachihoko_finial(Vector((-0.92, 0.0, mx.z - 0.24)), Vector((-1.0, 0.0, 0.0)), scale=0.88)
        sc.add_shachihoko_finial(Vector((0.92, 0.0, mx.z - 0.24)), Vector((1.0, 0.0, 0.0)), scale=0.88)

    elif asset_name == "era_forge_tatara":
        # Blazing Tatara clay-iron smelting furnace: glowing molten slag core, glowing tuyere vents & bellows pipes (emission.png!)
        sc.add_ishigaki_cornerstones(mn, mx, z_bot=0.0, z_top=0.95, inset_frac=0.95, courses=3, mat_name="AAA_IshigakiStone")
        # Glowing molten furnace mouth & leaping chimney spark embers!
        sc.add_arch_orb(Vector((0.0, -0.58, 0.82)), 0.34, "AAA_ForgeEmberGlow", segs=14, rings=10, fluting=0.16)
        sc.add_arch_orb(Vector((0.0, 0.0, 2.75)), 0.32, "AAA_ForgeEmberGlow", segs=12, rings=8, fluting=0.18)
        for fi in range(5):
            ang = 2.0 * math.pi * fi / 5.0
            fp0 = Vector((math.cos(ang) * 0.14, math.sin(ang) * 0.14, 2.78))
            sc.add_arch_tube([fp0, fp0 + Vector((0, 0, 0.36)), fp0 + Vector((math.cos(ang) * 0.08, math.sin(ang) * 0.08, 0.72))], [0.10, 0.06, 0.015], "AAA_ForgeEmberGlow", sides=6)
        # Side wooden bellows pipes + glowing tuyere air nozzles
        for sgn in (-1.0, 1.0):
            for ty in (-0.28, 0.28):
                sc.add_cylinder(Vector((sgn * 0.56, ty, 0.65)), Vector((sgn * 1.02, ty, 0.42)), 0.075, 0.095, "AAA_ForgedIron", sides=8, segs=1)
                sc.add_arch_orb(Vector((sgn * 0.58, ty, 0.65)), 0.075, "AAA_ForgeEmberGlow", segs=8, rings=6)

    elif asset_name == "bldg_scaffolding":
        # Detailed bamboo scaffolding: raised bamboo internode rings + helical hemp rope lashings (nawashibari) at every junction!
        for sx in (-2.25, 0.0, 2.25):
            for sy in (-2.25, 2.25):
                # Vertical bamboo scaffold pole with raised internode joints
                sc.add_cylinder(Vector((sx, sy, 0.0)), Vector((sx, sy, 2.35)), 0.065, 0.058, "AAA_Bamboo", sides=8, segs=4)
                for nz in (0.45, 0.95, 1.45, 1.95):
                    sc.add_arch_torus(Vector((sx, sy, nz)), Vector((0, 0, 1)), 0.072, 0.016, "AAA_Bamboo", major_segs=10, minor_segs=5)
                # Criss-cross helical hemp rope lashings at ledger junctions!
                for lz in (1.05, 2.05):
                    sc.add_arch_torus(Vector((sx, sy, lz)), Vector((0.7, 0.7, 0.3)), 0.095, 0.026, "AAA_HempRope", major_segs=12, minor_segs=6, wave_amp=0.008, wave_freq=6)
                    sc.add_arch_torus(Vector((sx, sy, lz)), Vector((-0.7, 0.7, 0.3)), 0.095, 0.026, "AAA_HempRope", major_segs=12, minor_segs=6, wave_amp=0.008, wave_freq=6)
        # Horizontal bamboo cross-ledgers + wooden builder walkway planks
        for lz in (1.05, 2.05):
            for sy in (-2.25, 2.25):
                sc.add_cylinder(Vector((-2.45, sy, lz)), Vector((2.45, sy, lz)), 0.052, 0.052, "AAA_Bamboo", sides=8, segs=3)
            for sx in (-2.25, 2.25):
                sc.add_cylinder(Vector((sx, -2.45, lz)), Vector((sx, 2.45, lz)), 0.052, 0.052, "AAA_Bamboo", sides=8, segs=3)
        # Hanging team-colored builder cloth pennant (alpha=0.0!)
        sc.add_clan_nobori_banner(Vector((-2.35, -2.35, 0.0)), height=2.55, flag_width=0.48, flag_height=1.20, facing_yaw=0.35, pole_mat="AAA_Bamboo")

    sc.commit()

    out_meshes = [main_obj]
    overrides = {clean_main_name: 1}
    protected = set()
    if water_wheel is not None:
        out_meshes.append(water_wheel)
        overrides[water_wheel.name] = 1
        protected.add(water_wheel.name)
    return out_meshes, overrides, protected


# ---------------------------------------------------------------------------
# 10. Unified Master Remaster Pipeline for One Building Asset
# ---------------------------------------------------------------------------
def remaster_one_building(asset_name: str) -> dict:
    spec = ASSET_SPECS[asset_name]
    src_glb = SRC_MODELS_DIR / f"{asset_name}.glb"
    out_glb = OUT_BLDG_DIR / f"{asset_name}.glb"
    t0 = time.perf_counter()

    print(f"\n======================================================================", flush=True)
    print(f"[Worker 3A] REMASTERING {asset_name} ({spec['tier'].upper()}, {spec['tex_size']}px, target {spec['min_tris']:,}..{spec['max_tris']:,} tris)", flush=True)
    print(f"======================================================================", flush=True)

    _, meshes, _ = import_reference_glb(src_glb)
    setup_cycles_optix(bpy.context.scene)

    # Preserve all source UVs as 'UVSource' BEFORE joining/sculpting so source textures & alpha survive 100%!
    preserve_source_uvs_and_wire_materials(meshes)

    pivot_parents: dict[str, Vector] = {}
    if asset_name == "bldg_jp_castle":
        meshes, overrides, protected = _sculpt_castle(meshes)
    elif asset_name == "bldg_jp_tc":
        meshes, overrides, protected = _sculpt_tc(meshes)
    elif asset_name == "bldg_jp_shrine":
        meshes, overrides, protected = _sculpt_shrine(meshes)
    elif asset_name == "bldg_jp_dojo":
        meshes, overrides, protected = _sculpt_dojo(meshes)
    elif asset_name == "bldg_jp_hero_altar":
        meshes, overrides, protected = _sculpt_hero_altar(meshes)
    elif asset_name == "bldg_jp_demon_barracks":
        meshes, overrides, protected = _sculpt_demon_barracks(meshes)
    elif asset_name == "bldg_jp_gate":
        meshes, overrides, protected, pivot_parents = _sculpt_gate(meshes)
    else:
        meshes, overrides, protected = _sculpt_secondary_or_module(asset_name, meshes)

    # Re-wire any newly added material slots cleanly while keeping UVSource on all meshes
    preserve_source_uvs_and_wire_materials(meshes)

    # Edge-creased architectural preprocessing + Catmull-Clark Subdivision + 3D relief + exact LOD0 budget
    preprocess_arch_meshes(meshes)
    lod0_tris = apply_arch_subsurf_and_sculpt(
        meshes,
        target_min_tris=spec["min_tris"],
        target_max_tris=spec["max_tris"],
        disp_strength=spec["disp"],
        subsurf_overrides=overrides,
        protected_meshes=protected,
    )

    # Compute building scale for scale-consistent procedural bump frequencies
    mn, mx = _get_world_bbox(meshes)
    asset_scale = max((mx - mn).length * 0.25, 1.0)

    # Unified non-overlapping UVMap atlas across all meshes of the building
    uv_area = build_arch_uv_atlas(meshes)

    # Enhance materials with architectural procedural micro-bump & CHANNEL_PACKED team alpha preservation
    mat_meta = enhance_building_materials(meshes, asset_scale=asset_scale)

    # Cycles OptiX GPU baking (lockfile held ONLY during GPU bake passes!)
    tex_dir = bake_building_textures(
        asset_name,
        meshes,
        mat_meta,
        resolution=spec["tex_size"],
        has_team_color=spec["has_team_color"],
    )

    # Build lean 512px WEBP preview export material & generate 4-tier LODs (_LOD0.._LOD3)
    export_mat = build_aaa_export_material(asset_name, tex_dir, preview_size=512)
    finalize_building_lods(
        meshes,
        export_mat,
        pivot_parents=pivot_parents,
        lod_ratios=(0.42, 0.15, 0.035),
        min_lod3_tris=160,
    )

    # Clean purge & atomic glTF 2.0 (.glb) export
    export_aaa_glb(None, out_glb)

    elapsed = time.perf_counter() - t0
    print(f"[DONE] {asset_name}: LOD0={lod0_tris:,} tris | UV={uv_area:.3f} | {elapsed:.1f}s", flush=True)
    return {"name": asset_name, "lod0_tris": lod0_tris, "uv_area": uv_area, "elapsed": elapsed}


# ---------------------------------------------------------------------------
# 11. CLI Entrypoint
# ---------------------------------------------------------------------------
def _parse_args() -> tuple[list[str], bool]:
    argv = sys.argv
    user_args = argv[argv.index("--") + 1:] if "--" in argv else []
    only_list: list[str] = []
    skip_existing = False
    batch = "all"

    i = 0
    while i < len(user_args):
        a = user_args[i]
        if a == "--only" and i + 1 < len(user_args):
            only_list.extend(x.strip() for x in user_args[i + 1].split(",") if x.strip())
            i += 2
        elif a == "--skip-existing":
            skip_existing = True
            i += 1
        elif a == "--batch" and i + 1 < len(user_args):
            batch = user_args[i + 1].strip().lower()
            i += 2
        else:
            i += 1

    if only_list:
        for nm in only_list:
            if nm not in ASSET_SPECS:
                raise SystemExit(f"Unknown building asset '{nm}'. Valid: {', '.join(ASSET_ORDER)}")
        selected = only_list
    elif batch == "landmarks":
        selected = [k for k in ASSET_ORDER if ASSET_SPECS[k]["tier"] == "landmark"]
    elif batch == "secondary":
        selected = [k for k in ASSET_ORDER if ASSET_SPECS[k]["tier"] != "landmark"]
    else:
        selected = list(ASSET_ORDER)

    return selected, skip_existing


def main() -> None:
    t_all = time.perf_counter()
    selected, skip_existing = _parse_args()
    OUT_BLDG_DIR.mkdir(parents=True, exist_ok=True)
    results = []

    for name in selected:
        out_glb = OUT_BLDG_DIR / f"{name}.glb"
        tex_ok = all((OUT_TEX_ROOT / name / fn).exists() for fn in ("albedo.png", "normal.png", "orm.png", "comic_mask.png", "emission.png"))
        if skip_existing and out_glb.exists() and tex_ok:
            print(f"[SKIP] {name} already remastered & baked.", flush=True)
            continue
        results.append(remaster_one_building(name))

    print("\n======================================================================", flush=True)
    print(f"[Worker 3A] Completed {len(results)} building remaster(s) in {time.perf_counter()-t_all:.1f}s", flush=True)
    for r in results:
        print(f"  {r['name']:24s} | LOD0={r['lod0_tris']:7,d} tris | UV={r['uv_area']:.3f} | {r['elapsed']:5.1f}s", flush=True)
    print("======================================================================", flush=True)


if __name__ == "__main__":
    main()
