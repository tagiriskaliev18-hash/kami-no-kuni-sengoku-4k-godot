"""
Builds Sengoku Siege Workshop (`bldg_jp_siege_workshop.glb`) in Blender 5.3:
  assets/raw_glb/buildings/bldg_jp_siege_workshop.glb

Features:
- Heavy stone plinth base (-3.45..+3.45m, sunk to Z=-1.6m for terrain slope fit)
- Timber-framed open siege foundry bay with dark kawara tiled hip-and-gable roof,
  golden oni-tile ridge caps, timber eaves rafters & plaster walls
- Wooden A-frame gantry crane jutting over the forecourt with pulley & cannon cradle
- Cast-bronze dragon cannon barrel resting on heavy oak trestle + glowing forge brazier
- Leaning crimson-lacquered carriage wheels, stacked gunpowder kegs & cannonball pyramid
- Twin Sengoku nobori banners (`Mat_TeamCloth`) for dynamic team-color readability
"""

from __future__ import annotations

import math
import os
import time
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

PROJ_ROOT = Path(__file__).resolve().parents[2]
OUT_GLB = PROJ_ROOT / "assets" / "raw_glb" / "buildings" / "bldg_jp_siege_workshop.glb"


def make_mat(name: str, rgba: tuple[float, float, float, float], rough: float = 0.72,
             metal: float = 0.06, emission: tuple[float, float, float] | None = None,
             em_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if emission is not None and em_strength > 0.0:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = em_strength
    return mat


def add_box(bm: bmesh.types.BMesh, center: Vector, size: Vector,
            rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
            mat_idx: int = 0) -> None:
    mat = Matrix.Translation(center) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((size.x, size.y, size.z, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = set(res["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
            f.smooth = False


def add_cyl(bm: bmesh.types.BMesh, p0: Vector, p1: Vector, r0: float, r1: float,
            segs: int = 12, mat_idx: int = 0, smooth: bool = True) -> None:
    d = p1 - p0
    length = d.length
    if length < 1e-5:
        return
    mid = (p0 + p1) * 0.5
    q = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized())
    xf = Matrix.Translation(mid) @ q.to_matrix().to_4x4()
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r0, radius2=r1, depth=length, matrix=xf)
    verts = set(res["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
            f.smooth = smooth


def add_sphere(bm: bmesh.types.BMesh, center: Vector, radius: float,
               scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
               segs: int = 12, rings: int = 8, mat_idx: int = 0) -> None:
    xf = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    res = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius, matrix=xf)
    verts = set(res["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True


def add_wheel(bm: bmesh.types.BMesh, center: Vector, normal_axis: str, radius: float,
              rim_thick: float, tire_w: float, mat_wood: int, mat_iron: int, spokes: int = 8) -> None:
    rot = (0.0, math.pi * 0.5, 0.0) if normal_axis == "X" else (math.pi * 0.5, 0.0, 0.0)
    # Outer rim & iron tire (octagonal torus via segments)
    n_seg = 18
    rm = rot_mat = Euler(rot, "XYZ").to_matrix()
    for i in range(n_seg):
        a0 = (i / n_seg) * math.tau
        a1 = ((i + 1) / n_seg) * math.tau
        p0 = center + rm @ Vector((math.cos(a0) * radius, math.sin(a0) * radius, 0.0))
        p1 = center + rm @ Vector((math.cos(a1) * radius, math.sin(a1) * radius, 0.0))
        add_cyl(bm, p0, p1, rim_thick, rim_thick, segs=6, mat_idx=mat_iron, smooth=False)
        p0_in = center + rm @ Vector((math.cos(a0) * (radius - rim_thick * 0.65), math.sin(a0) * (radius - rim_thick * 0.65), 0.0))
        p1_in = center + rm @ Vector((math.cos(a1) * (radius - rim_thick * 0.65), math.sin(a1) * (radius - rim_thick * 0.65), 0.0))
        add_cyl(bm, p0_in, p1_in, rim_thick * 0.85, rim_thick * 0.85, segs=6, mat_idx=mat_wood, smooth=False)
    # Hub & spokes
    hub_a = center + rm @ Vector((0.0, 0.0, -tire_w * 0.55))
    hub_b = center + rm @ Vector((0.0, 0.0, tire_w * 0.55))
    add_cyl(bm, hub_a, hub_b, radius * 0.22, radius * 0.22, segs=10, mat_idx=mat_iron)
    for s in range(spokes):
        ang = (s / spokes) * math.tau
        tip = center + rm @ Vector((math.cos(ang) * (radius - rim_thick * 0.5), math.sin(ang) * (radius - rim_thick * 0.5), 0.0))
        add_cyl(bm, center, tip, rim_thick * 0.52, rim_thick * 0.48, segs=6, mat_idx=mat_wood, smooth=False)


def add_roof_tier(bm: bmesh.types.BMesh, cx: float, cy: float, z_base: float,
                  half_w: float, half_d: float, peak_h: float, eave_over: float,
                  mat_tile: int, mat_wood: int, mat_gold: int) -> None:
    """Traditional Sengoku upturned tiled hip-and-gable roof tier."""
    # Sloped 4-sided hipped skirt built from angled beams/plates so tiles read sharply
    ridge_half_w = max(0.4, half_w * 0.42)
    z_peak = z_base + peak_h
    w_out = half_w + eave_over
    d_out = half_d + eave_over

    # Front (-Y) and Back (+Y) roof slopes (angled downward from high center ridge outward to eaves ^)
    for sy in (-1.0, 1.0):
        p_eave = Vector((cx, cy + sy * d_out, z_base - 0.10))
        p_top = Vector((cx, cy + sy * 0.14, z_peak))
        slope_vec = p_top - p_eave
        slope_len = slope_vec.length
        ang_x = math.atan2(slope_vec.z, abs(slope_vec.y))
        # Positive rot_x in Blender lifts +Y toward +Z: front (-Y->+Y ridge) needs +ang_x; back (ridge->+Y eave) needs -ang_x
        pitch = ang_x if sy < 0 else -ang_x
        mid = (p_eave + p_top) * 0.5
        nrm = Euler((pitch, 0.0, 0.0), "XYZ").to_matrix() @ Vector((0.0, 0.0, 1.0))
        add_box(bm, mid, Vector((w_out * 2.0, slope_len, 0.16)), rot_euler=(pitch, 0.0, 0.0), mat_idx=mat_tile)
        # Raised kawara tile ribs across width sitting cleanly ON TOP of the pitched roof deck
        n_ribs = 11
        for ri in range(n_ribs):
            rx = cx - w_out + 0.25 + (ri / (n_ribs - 1)) * (w_out * 2.0 - 0.5)
            rmid = Vector((rx, mid.y, mid.z)) + nrm * 0.095
            add_box(bm, rmid, Vector((0.08, slope_len * 1.01, 0.08)), rot_euler=(pitch, 0.0, 0.0), mat_idx=mat_tile)
        # Exposed timber rafter trim along outer eave edge
        add_box(bm, Vector((cx, cy + sy * (d_out + 0.05), z_base - 0.14)), Vector((w_out * 2.06, 0.18, 0.16)), mat_idx=mat_wood)

    # Left/Right side gables + dark wood gable infill fitted strictly UNDER the sloped roof tiles
    for sx in (-1.0, 1.0):
        add_box(bm, Vector((cx + sx * (w_out + 0.04), cy, z_base - 0.06)), Vector((0.18, d_out * 2.06, 0.18)), mat_idx=mat_wood)
        step_h = max(0.16, peak_h * 0.22)
        for ti in range(4):
            t = ti / 3.0
            gz = z_base + 0.12 + t * (peak_h - 0.34)
            z_top = gz + step_h * 0.5
            allowed_half = 0.14 + max(0.0, (z_peak - 0.12 - z_top) / max(0.15, peak_h + 0.10)) * (d_out - 0.14)
            gw = max(0.24, min(half_d * 1.85, allowed_half * 1.85))
            add_box(bm, Vector((cx + sx * (half_w - 0.06), cy, gz)), Vector((0.14, gw, step_h)), mat_idx=mat_wood)

    # Main top ridge beam + upturned golden dragon/oni finials
    add_box(bm, Vector((cx, cy, z_peak + 0.10)), Vector((w_out * 2.04, 0.34, 0.28)), mat_idx=mat_tile)
    add_box(bm, Vector((cx, cy, z_peak + 0.25)), Vector((w_out * 2.08, 0.22, 0.10)), mat_idx=mat_gold)
    for sx in (-1.0, 1.0):
        add_box(bm, Vector((cx + sx * (w_out + 0.02), cy, z_peak + 0.38)), Vector((0.28, 0.30, 0.38)),
                rot_euler=(0.0, sx * 0.24, 0.0), mat_idx=mat_gold)


def build_siege_workshop() -> bpy.types.Object:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # Materials
    m_stone = make_mat("Mat_StonePlinth", (0.36, 0.35, 0.33, 1.0), rough=0.90)       # 0
    m_wood = make_mat("Mat_OakTimber", (0.24, 0.14, 0.08, 1.0), rough=0.80)          # 1
    m_dark_w = make_mat("Mat_DarkPlank", (0.12, 0.08, 0.06, 1.0), rough=0.84)        # 2
    m_plaster = make_mat("Mat_PlasterWall", (0.82, 0.78, 0.69, 1.0), rough=0.88)     # 3
    m_tile = make_mat("Mat_KawaraRoof", (0.14, 0.16, 0.20, 1.0), rough=0.58, metal=0.15)  # 4
    m_bronze = make_mat("Mat_CastBronze", (0.42, 0.31, 0.15, 1.0), rough=0.34, metal=0.88) # 5
    m_iron = make_mat("Mat_ForgedIron", (0.14, 0.15, 0.17, 1.0), rough=0.42, metal=0.86)   # 6
    m_lacquer = make_mat("Mat_RedLacquer", (0.62, 0.09, 0.07, 1.0), rough=0.34, metal=0.12) # 7
    m_gold = make_mat("Mat_GoldTrim", (0.86, 0.68, 0.22, 1.0), rough=0.28, metal=0.90)     # 8
    m_ember = make_mat("Mat_ForgeEmbers", (1.0, 0.34, 0.06, 1.0), rough=0.35, emission=(1.0, 0.36, 0.06), em_strength=3.6) # 9
    m_rope = make_mat("Mat_HempRope", (0.64, 0.54, 0.36, 1.0), rough=0.88)           # 10

    mats = [m_stone, m_wood, m_dark_w, m_plaster, m_tile, m_bronze, m_iron, m_lacquer, m_gold, m_ember, m_rope]

    bm = bmesh.new()

    # 1. Stepped stone foundation plinth (extends to Z=-1.6 so steep slopes never show gaps)
    add_box(bm, Vector((0.0, 0.0, -0.65)), Vector((6.9, 6.6, 2.0)), mat_idx=0)
    # Stone front forecourt apron (-Y)
    add_box(bm, Vector((0.0, -2.5, 0.18)), Vector((6.4, 2.2, 0.42)), mat_idx=0)
    # Corner stone blocks for chiseled Sengoku castle masonry silhouette
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            add_box(bm, Vector((sx * 3.25, sy * 3.10, 0.32)), Vector((0.55, 0.55, 0.48)), mat_idx=0)

    # 2. Heavy timber pillars & workshop enclosure (open along front -Y for clear forge & cannon view)
    pillar_coords = [
        (-2.95, 2.65), (-1.0, 2.65), (1.0, 2.65), (2.95, 2.65),
        (-2.95, 0.35), (2.95, 0.35),
        (-2.95, -1.75), (2.95, -1.75),
    ]
    for px, py in pillar_coords:
        add_box(bm, Vector((px, py, 1.80)), Vector((0.30, 0.30, 3.05)), mat_idx=2)
        add_box(bm, Vector((px, py, 0.44)), Vector((0.40, 0.40, 0.24)), mat_idx=0)  # stone column plinth

    # Back wall & side timber-plaster walls (recessed open workshop bay on front -Y)
    add_box(bm, Vector((0.0, 2.65, 1.72)), Vector((5.9, 0.24, 2.75)), mat_idx=3)
    add_box(bm, Vector((0.0, 2.68, 1.65)), Vector((6.0, 0.14, 0.22)), mat_idx=2)
    for sx in (-1.0, 1.0):
        add_box(bm, Vector((sx * 2.95, 1.50, 1.72)), Vector((0.24, 2.35, 2.75)), mat_idx=3)
        # Half-height wooden side workbench rails forward to front pillar
        add_box(bm, Vector((sx * 2.95, -0.70, 0.95)), Vector((0.22, 2.10, 1.20)), mat_idx=2)

    # Timber floor deck inside workshop
    add_box(bm, Vector((0.0, 0.60, 0.38)), Vector((5.85, 4.35, 0.12)), mat_idx=1)

    # Horizontal lintel & header beams supporting lower roof
    add_box(bm, Vector((0.0, -1.75, 3.18)), Vector((6.25, 0.28, 0.28)), mat_idx=1)
    add_box(bm, Vector((0.0, 2.65, 3.18)), Vector((6.25, 0.28, 0.28)), mat_idx=1)
    for sx in (-1.0, 1.0):
        add_box(bm, Vector((sx * 2.95, 0.45, 3.18)), Vector((0.28, 4.70, 0.28)), mat_idx=1)

    # 3. Main Roof + Upper Foundry Exhaust Pavilion Tier (chimney skylight look!)
    add_roof_tier(bm, 0.0, 0.45, 3.30, half_w=3.25, half_d=2.45, peak_h=1.55, eave_over=0.72,
                  mat_tile=4, mat_wood=1, mat_gold=8)
    # Upper smoke-vent monitor cupola over back forge
    add_box(bm, Vector((0.0, 1.15, 4.85)), Vector((2.65, 1.85, 0.85)), mat_idx=2)
    add_box(bm, Vector((0.0, 1.15, 4.92)), Vector((2.72, 1.92, 0.32)), mat_idx=3)
    add_roof_tier(bm, 0.0, 1.15, 5.25, half_w=1.55, half_d=1.15, peak_h=0.95, eave_over=0.45,
                  mat_tile=4, mat_wood=1, mat_gold=8)

    # 4. Signature A-Frame Siege Gantry Crane jutting out Front-Left (-X, -Y)
    c_x = -1.65
    for ax in (-0.75, 0.75):
        add_cyl(bm, Vector((c_x + ax, -1.70, 0.36)), Vector((c_x + ax * 0.55, -2.55, 3.45)), 0.12, 0.10, segs=8, mat_idx=1, smooth=False)
    add_box(bm, Vector((c_x, -2.55, 3.50)), Vector((1.75, 0.26, 0.24)), mat_idx=1)
    # Diagonal heavy hoist jib beam projecting forward
    add_cyl(bm, Vector((c_x, -0.75, 3.25)), Vector((c_x, -3.15, 3.85)), 0.14, 0.11, segs=8, mat_idx=1, smooth=False)
    # Hanging hemp ropes & iron grapple cradling a suspended spare bronze cannon ring
    add_cyl(bm, Vector((c_x, -2.95, 3.80)), Vector((c_x, -2.95, 1.75)), 0.04, 0.04, segs=8, mat_idx=10)
    add_box(bm, Vector((c_x, -2.95, 1.72)), Vector((0.36, 0.36, 0.24)), mat_idx=6)
    add_cyl(bm, Vector((c_x - 0.65, -2.95, 1.42)), Vector((c_x + 0.65, -2.95, 1.42)), 0.22, 0.19, segs=12, mat_idx=5)

    # 5. Cast-Bronze Imperial Dragon Cannon on Heavy Trestle inside Open Bay (center-front)
    can_y0, can_y1 = -1.35, 1.05
    for ty in (-0.95, 0.45):
        add_box(bm, Vector((0.35, ty, 0.72)), Vector((1.25, 0.32, 0.62)), mat_idx=1)
    # Cannon barrel pointing boldly out forward-right
    add_cyl(bm, Vector((0.35, 0.90, 1.24)), Vector((0.35, -1.65, 1.30)), 0.34, 0.25, segs=16, mat_idx=5)
    # Decorative bronze reinforcing rings & sculpted dragon-mouth muzzle collar
    for ry in (0.55, -0.10, -0.75, -1.55):
        t = (0.90 - ry) / 2.55
        r = 0.35 * (1.0 - t * 0.24) + 0.045
        add_cyl(bm, Vector((0.35, ry + 0.08, 1.24 + t * 0.06)), Vector((0.35, ry - 0.08, 1.24 + t * 0.06)), r, r, segs=14, mat_idx=8)
    add_sphere(bm, Vector((0.35, 1.02, 1.24)), 0.26, mat_idx=5)  # breech cascabel knob

    # 6. Glowing Blacksmith Forge Brazier & Anvil on Left Interior
    add_box(bm, Vector((-1.95, 1.25, 0.85)), Vector((1.25, 1.05, 0.90)), mat_idx=0)
    add_sphere(bm, Vector((-1.95, 1.25, 1.32)), 0.42, scale=(1.1, 0.9, 0.45), mat_idx=9)  # glowing embers
    add_box(bm, Vector((-1.95, 0.05, 0.82)), Vector((0.52, 0.85, 0.42)), mat_idx=6)        # heavy anvil

    # 7. Leaning Spoked Siege Carriage Wheels + Gunpowder Barrels + Cannonball Pyramid (Front-Right)
    add_wheel(bm, Vector((2.45, -1.92, 0.88)), "Y", radius=0.64, rim_thick=0.075, tire_w=0.14, mat_wood=7, mat_iron=6, spokes=10)
    add_wheel(bm, Vector((2.65, -1.68, 0.88)), "Y", radius=0.64, rim_thick=0.075, tire_w=0.14, mat_wood=7, mat_iron=6, spokes=10)

    # Stacked iron-banded gunpowder kegs
    for kx, ky, kz in ((1.85, -2.55, 0.72), (2.45, -2.65, 0.72), (2.15, -2.60, 1.36)):
        add_cyl(bm, Vector((kx, ky, kz - 0.34)), Vector((kx, ky, kz + 0.34)), 0.28, 0.28, segs=12, mat_idx=1)
        add_cyl(bm, Vector((kx, ky, kz - 0.18)), Vector((kx, ky, kz - 0.12)), 0.295, 0.295, segs=12, mat_idx=6)
        add_cyl(bm, Vector((kx, ky, kz + 0.12)), Vector((kx, ky, kz + 0.18)), 0.295, 0.295, segs=12, mat_idx=6)

    # Pyramid of cast-iron siege cannonballs on stone forecourt
    bx0, by0 = 1.05, -2.85
    for row in range(3):
        for col in range(3):
            if row + col > 3:
                continue
            add_sphere(bm, Vector((bx0 + row * 0.26, by0 + col * 0.26, 0.50)), 0.13, segs=10, rings=7, mat_idx=6)
    add_sphere(bm, Vector((bx0 + 0.26, by0 + 0.26, 0.72)), 0.13, segs=10, rings=7, mat_idx=6)

    mesh = bpy.data.meshes.new("SiegeWorkshop_Main")
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    main_obj = bpy.data.objects.new("SiegeWorkshop_Main", mesh)
    bpy.context.scene.collection.objects.link(main_obj)
    for m in mats:
        main_obj.data.materials.append(m)

    # 8. Separate Team-Color Sengoku Nobori Banners (`SiegeWorkshop_Banners` with `Mat_TeamCloth`)
    mat_team = make_mat("Mat_TeamCloth", (0.16, 0.38, 0.76, 1.0), rough=0.75)
    bm_b = bmesh.new()
    for sx in (-1.0, 1.0):
        px = sx * 3.15
        py = -2.25
        # Bamboo banner pole (in main object wood look? Let's put pole in dark frame or iron, cloth in banner)
        add_box(bm_b, Vector((px, py - 0.08, 2.35)), Vector((0.68, 0.04, 2.20)), mat_idx=0)
    bmesh_d = bpy.data.meshes.new("SiegeWorkshop_Banners")
    bm_b.normal_update()
    bm_b.to_mesh(bmesh_d)
    bm_b.free()
    b_obj = bpy.data.objects.new("SiegeWorkshop_Banners", bmesh_d)
    bpy.context.scene.collection.objects.link(b_obj)
    b_obj.data.materials.append(mat_team)

    # Banner poles added to main object mesh so poles keep dark lacquer color
    bm_p = bmesh.new()
    bm_p.from_mesh(main_obj.data)
    for sx in (-1.0, 1.0):
        px = sx * 3.15
        py = -2.25
        add_cyl(bm_p, Vector((px, py, 0.36)), Vector((px, py, 3.62)), 0.045, 0.035, segs=8, mat_idx=2)
        add_cyl(bm_p, Vector((px - 0.38, py, 3.48)), Vector((px + 0.38, py, 3.48)), 0.03, 0.03, segs=8, mat_idx=8)
    bm_p.normal_update()
    bm_p.to_mesh(main_obj.data)
    bm_p.free()

    return main_obj


def export_glb() -> None:
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="SELECT")
    tmp = OUT_GLB.with_name(f".{OUT_GLB.stem}.tmp.glb")
    if tmp.exists():
        tmp.unlink()
    bpy.ops.export_scene.gltf(
        filepath=str(tmp),
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    os.replace(tmp, OUT_GLB)
    print(f"[SiegeWorkshop GLB] Exported -> {OUT_GLB} ({OUT_GLB.stat().st_size / 1024.0:.1f} KB)", flush=True)


def main() -> None:
    t0 = time.perf_counter()
    build_siege_workshop()
    export_glb()
    print(f"[SiegeWorkshop] Done in {time.perf_counter() - t0:.2f}s!", flush=True)


if __name__ == "__main__":
    main()
