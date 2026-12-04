"""
Builds the Upgraded Trojan-Horse Stealth Unit: Баранья повозка (`unit_ram_bomb_cart.glb`)
in Blender 5.3 as a FULL-SIZE 2-HORSE GRAND MERCHANT WAGON WITH COACHMAN:
  assets/raw_glb/units/unit_ram_bomb_cart.glb

Visual & Gameplay Design:
- TWO rigged, animated draft horses (`Horse_Armature_L`, `Horse_Armature_R`) imported from
  `unit_cavalry.glb` pulling side-by-side in front (-Y forward in Blender / +Z in Godot),
  wearing merchant leather harnesses & wooden yoke/shafts.
- Peaceful COACHMAN (ямщик) seated on the elevated front wooden driver's bench wearing a
  humble indigo peasant tunic + woven straw kasa hat (from `unit_villager.glb`), holding
  twin leather reins connected forward to both horses.
- GRAND 4-WHEELED TIMBER MERCHANT WAGON with 4 spoked oak-and-iron wheels
  (`Cart_Wheel_FL`, `Cart_Wheel_FR`, `Cart_Wheel_RL`, `Cart_Wheel_RR`) centered at exact
  axle origins for smooth rotation in `WorldController.gd`.
- Front cargo bed: burlap rice sacks & merchant crates (Trojan trade disguise!).
- Rear cargo bed: 3 VERY PLUMP, HEAVY WOOLLY RAMS ("очень жирные и увесистые бараны")
  with curled horns & fluffy rounded wool, hiding bundled red dynamite sticks, ropes,
  and fuses tucked tightly underneath their bellies & inside wool crevices (visible on close zoom!).
"""

from __future__ import annotations

import math
import os
import random
import sys
import time
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import import_reference_glb  # noqa: E402

PROJ_ROOT = Path(__file__).resolve().parents[2]
SRC_CAVALRY_GLB = PROJ_ROOT / "assets" / "raw_glb" / "units" / "unit_cavalry.glb"
SRC_SHEEP_GLB = PROJ_ROOT / "assets" / "raw_glb" / "yokai_animals" / "animal_sheep.glb"
SRC_VILLAGER_GLB = PROJ_ROOT / "assets" / "raw_glb" / "units" / "unit_villager.glb"
OUT_GLB = PROJ_ROOT / "assets" / "raw_glb" / "units" / "unit_ram_bomb_cart.glb"
COACHMAN_FACE_PATH = PROJ_ROOT / "assets" / "raw_glb" / "units" / "unit_ram_bomb_cart_face.png"


def make_mat(name: str, rgba: tuple[float, float, float, float], rough: float = 0.72,
             metal: float = 0.05, emission: tuple[float, float, float] | None = None,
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
    xf = Matrix.Translation(center) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((size.x, size.y, size.z, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=xf)
    verts = set(res["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
            f.smooth = False


def add_cyl(bm: bmesh.types.BMesh, p0: Vector, p1: Vector, r0: float, r1: float,
            segs: int = 10, mat_idx: int = 0, smooth: bool = True) -> None:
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
               segs: int = 14, rings: int = 9, mat_idx: int = 0) -> None:
    xf = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    res = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius, matrix=xf)
    verts = set(res["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True


def create_wheel_mesh(name: str, axle_world: Vector, radius: float,
                      mat_wood: bpy.types.Material, mat_iron: bpy.types.Material) -> bpy.types.Object:
    """Create a large spoked oak-and-iron wagon wheel centered at (0,0,0) in local space at exact axle hub."""
    bm = bmesh.new()
    rim_t = 0.052
    hub_w = 0.16
    n_seg = 18
    for i in range(n_seg):
        a0 = (i / n_seg) * math.tau
        a1 = ((i + 1) / n_seg) * math.tau
        p0 = Vector((0.0, math.cos(a0) * radius, math.sin(a0) * radius))
        p1 = Vector((0.0, math.cos(a1) * radius, math.sin(a1) * radius))
        add_cyl(bm, p0, p1, rim_t * 0.72, rim_t * 0.72, segs=6, mat_idx=1, smooth=False)
        p0_in = Vector((0.0, math.cos(a0) * (radius - rim_t * 0.65), math.sin(a0) * (radius - rim_t * 0.65)))
        p1_in = Vector((0.0, math.cos(a1) * (radius - rim_t * 0.65), math.sin(a1) * (radius - rim_t * 0.65)))
        add_cyl(bm, p0_in, p1_in, rim_t * 0.85, rim_t * 0.85, segs=6, mat_idx=0, smooth=False)
    add_cyl(bm, Vector((-hub_w * 0.5, 0.0, 0.0)), Vector((hub_w * 0.5, 0.0, 0.0)),
            radius * 0.22, radius * 0.22, segs=12, mat_idx=1)
    for s in range(10):
        ang = (s / 10.0) * math.tau
        add_cyl(bm, Vector((0.0, 0.0, 0.0)),
                Vector((0.0, math.cos(ang) * (radius - rim_t * 0.45), math.sin(ang) * (radius - rim_t * 0.45))),
                rim_t * 0.44, rim_t * 0.40, segs=6, mat_idx=0, smooth=False)

    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat_wood)
    obj.data.materials.append(mat_iron)
    obj.location = axle_world
    return obj


def add_plump_sheep(bm: bmesh.types.BMesh, center: Vector, yaw: float,
                    scale_m: float, mat_wool: int, mat_skin: int, mat_horn: int,
                    mat_dyna: int, mat_rope: int, mat_fuse: int, seed: int) -> None:
    """Sculpt a VERY PLUMP, HEAVY woolly ram/sheep PLUS hidden dynamite tucked underneath & inside wool."""
    rng = random.Random(seed)
    rot_m = Euler((0.0, 0.0, yaw), "XYZ").to_matrix()

    def wpt(local_p: Vector) -> Vector:
        return center + rot_m @ (local_p * scale_m)

    # Massive round chunky woolly body made of smooth overlapping fluffy wool spheres
    add_sphere(bm, wpt(Vector((0.0, 0.0, 0.24))), 0.34 * scale_m, scale=(1.15, 1.42, 1.04), segs=16, rings=10, mat_idx=mat_wool)
    for _ in range(16):
        ox = rng.uniform(-0.24, 0.24)
        oy = rng.uniform(-0.32, 0.32)
        oz = rng.uniform(0.08, 0.44)
        rad = rng.uniform(0.16, 0.24) * scale_m
        add_sphere(bm, wpt(Vector((ox, oy, oz))), rad, scale=(1.05, 1.12, 0.96), segs=12, rings=8, mat_idx=mat_wool)

    # Thick woolly neck & dark ram head facing outward (+Y back/sides)
    head_p = Vector((0.0, 0.44, 0.38))
    add_sphere(bm, wpt(head_p + Vector((0.0, -0.06, -0.02))), 0.19 * scale_m, segs=12, rings=8, mat_idx=mat_wool)
    add_sphere(bm, wpt(head_p + Vector((0.0, 0.11, -0.02))), 0.135 * scale_m, scale=(0.88, 1.28, 0.92), segs=12, rings=8, mat_idx=mat_skin)
    for sx in (-1.0, 1.0):
        add_sphere(bm, wpt(head_p + Vector((sx * 0.15, 0.04, 0.01))), 0.052 * scale_m, scale=(1.4, 0.6, 0.5), mat_idx=mat_skin)
    for sx in (-1.0, 1.0):
        horn_pts = [
            Vector((sx * 0.08, 0.05, 0.08)),
            Vector((sx * 0.20, 0.00, 0.13)),
            Vector((sx * 0.24, 0.09, 0.02)),
            Vector((sx * 0.20, 0.17, -0.06)),
        ]
        radii = [0.046 * scale_m, 0.040 * scale_m, 0.030 * scale_m, 0.018 * scale_m]
        for hi in range(len(horn_pts) - 1):
            add_cyl(bm, wpt(head_p + horn_pts[hi]), wpt(head_p + horn_pts[hi + 1]),
                    radii[hi], radii[hi + 1], segs=8, mat_idx=mat_horn)

    for lx in (-0.16, 0.16):
        for ly in (-0.24, 0.24):
            add_cyl(bm, wpt(Vector((lx, ly, 0.14))), wpt(Vector((lx, ly, -0.10))),
                    0.065 * scale_m, 0.050 * scale_m, segs=8, mat_idx=mat_skin)

    # HIDDEN DYNAMITE BUNDLE tucked tightly beneath the sheep's fat belly & wool crevices!
    for dy_x, dy_y, dy_z in ((-0.10, 0.02, 0.04), (0.10, -0.04, 0.05), (0.00, 0.00, 0.12)):
        add_cyl(bm, wpt(Vector((dy_x, dy_y - 0.18, dy_z))), wpt(Vector((dy_x, dy_y + 0.18, dy_z))),
                0.036 * scale_m, 0.036 * scale_m, segs=8, mat_idx=mat_dyna)
    add_cyl(bm, wpt(Vector((0.0, -0.06, 0.06))), wpt(Vector((0.0, 0.06, 0.06))),
            0.125 * scale_m, 0.125 * scale_m, segs=10, mat_idx=mat_rope)
    add_cyl(bm, wpt(Vector((0.0, 0.18, 0.05))), wpt(Vector((0.03, 0.25, -0.01))),
            0.013 * scale_m, 0.010 * scale_m, segs=6, mat_idx=mat_fuse)


def harness_two_draft_horses(horse_l_arm: bpy.types.Object, mat_tack: bpy.types.Material) -> list[tuple[float, float, float]]:
    """Restore TWO rigged, animated draft horses (`Horse_Armature_L`, `Horse_Armature_R`) pulling side-by-side
    in front (-Y forward), stripping war armor & barding while keeping horse anatomy + leather collars/bridles."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(SRC_CAVALRY_GLB))
    added = [o for o in bpy.data.objects if o not in before]
    horse_r_arm: bpy.types.Object | None = None
    for o in added:
        if o.type == "ARMATURE" and o.name.startswith("Horse_Armature"):
            horse_r_arm = o
            break

    assert horse_r_arm is not None, "Second horse armature failed to import"
    # Identify horse-anatomy meshes on horse_l_arm by vertex count (100% immune to Blender .011 -> .055 rename!)
    l_role_by_vcount: dict[int, str] = {}
    for o in list(bpy.data.objects):
        if o.parent == horse_l_arm and o.type == "MESH":
            n = o.name
            vc = len(o.data.vertices)
            if n.startswith("Cubo.003") or n.startswith("Cubo.054"):
                continue  # war armor/saddle — strip!
            elif n.startswith("Cubo.002") or n.startswith("Cubo.017"):
                l_role_by_vcount[vc] = "HAIR"
            elif n.startswith("Plano.006"):
                l_role_by_vcount[vc] = "BRIDLE"
            elif n.startswith("Cubo.011"):
                l_role_by_vcount[vc] = "BODY"
    print(f"  [DraftHorses] Left-horse anatomy vertex-count signature: {l_role_by_vcount}", flush=True)

    # Whitelist ONLY horse_r_arm + its horse-anatomy children using exact vertex-count signature!
    keep_horse_r = {horse_r_arm}
    for o in added:
        if o.parent == horse_r_arm and o.type == "MESH":
            if len(o.data.vertices) in l_role_by_vcount:
                keep_horse_r.add(o)
    for o in list(added):
        if o not in keep_horse_r and o.name in [x.name for x in bpy.data.objects]:
            bpy.data.objects.remove(o, do_unlink=True)
    horse_l_arm.name = "Horse_Armature_L"
    horse_r_arm.name = "Horse_Armature_R"

    coat_bay = make_mat("Mat_DraftHorseCoatL", (0.36, 0.20, 0.11, 1.0), rough=0.66)
    coat_dark = make_mat("Mat_DraftHorseCoatR", (0.22, 0.13, 0.08, 1.0), rough=0.68)
    mat_mane = make_mat("Mat_DraftHorseMane", (0.06, 0.05, 0.05, 1.0), rough=0.82)

    horse_configs = [
        (horse_l_arm, "L", (-0.54, -1.32, 0.0), coat_bay),
        (horse_r_arm, "R", (0.54,  -1.32, 0.0), coat_dark),
    ]
    horse_scale = 0.38
    deps = bpy.context.evaluated_depsgraph_get()
    rein_targets: list[tuple[float, float, float]] = []

    for arm_obj, side_tag, loc, coat_mat in horse_configs:
        arm_obj.location = loc
        arm_obj.scale = (horse_scale, horse_scale, horse_scale)
        hair_idx = 0
        for child in list(bpy.data.objects):
            if child.parent != arm_obj or child.type != "MESH":
                continue
            vc = len(child.data.vertices)
            role = l_role_by_vcount.get(vc, "")
            if not role:
                bpy.data.objects.remove(child, do_unlink=True)
                continue
            for p in child.data.polygons:
                p.use_smooth = True
            child.data.materials.clear()
            if role == "HAIR":
                hair_idx += 1
                child.data.materials.append(mat_mane)
                child.name = f"DraftHorse_Hair_{side_tag}_{hair_idx}"
            elif role == "BRIDLE":
                child.data.materials.append(mat_tack)
                child.name = f"DraftHorse_Bridle_{side_tag}"
            else:
                child.data.materials.append(coat_mat)
                child.name = f"DraftHorse_Body_{side_tag}"

        assert bpy.data.objects.get(f"DraftHorse_Body_{side_tag}") is not None, f"DraftHorse_Body_{side_tag} missing!"

        bpy.context.view_layer.update()
        deps.update()
        body_m = bpy.data.objects.get(f"DraftHorse_Body_{side_tag}")
        h_cx, h_cy, h_cz = loc[0], loc[1] - 0.85, 1.48
        if body_m is not None:
            em = body_m.evaluated_get(deps)
            me = em.to_mesh()
            wpts = [em.matrix_world @ v.co for v in me.vertices]
            em.to_mesh_clear()
            min_y = min(p.y for p in wpts)
            head_pts = [p for p in wpts if p.y < min_y + 0.35 and p.z > 1.20]
            if head_pts:
                h_cx = sum(p.x for p in head_pts) / len(head_pts)
                h_cy = min(p.y for p in head_pts) + 0.22
                h_cz = sum(p.z for p in head_pts) / len(head_pts) - 0.08

        bm_col = bmesh.new()
        col_y = loc[1] - 0.62
        for ci in range(16):
            a0 = (ci / 16.0) * math.tau
            a1 = ((ci + 1) / 16.0) * math.tau
            p0 = Vector((loc[0] + math.cos(a0) * 0.24, col_y + math.sin(a0) * 0.08, 1.05 + math.sin(a0) * 0.26))
            p1 = Vector((loc[0] + math.cos(a1) * 0.24, col_y + math.sin(a1) * 0.08, 1.05 + math.sin(a1) * 0.26))
            add_cyl(bm_col, p0, p1, 0.026, 0.026, segs=8, mat_idx=0)
        cmesh = bpy.data.meshes.new(f"DraftHorse_Collar_{side_tag}")
        bm_col.normal_update()
        bm_col.to_mesh(cmesh)
        bm_col.free()
        cobj = bpy.data.objects.new(f"DraftHorse_Collar_{side_tag}", cmesh)
        bpy.context.scene.collection.objects.link(cobj)
        cobj.data.materials.append(mat_tack)
        cobj.parent = arm_obj
        cobj.matrix_parent_inverse = arm_obj.matrix_world.inverted()

        rein_targets.append((h_cx, h_cy, h_cz))

    return rein_targets


def place_three_rams_in_cargo_bed(mat_horn: bpy.types.Material, mat_tack: bpy.types.Material) -> None:
    """Import 3 real `animal_sheep.glb` woolly rams (`Ram_Sheep_1..3`), attach curling golden horns,
    and place them cleanly INSIDE the wooden cargo bed (`Z_floor = 0.66`, `X in [-0.80, +0.80]`, `Y in [1.00, 2.95]`)."""
    assert SRC_SHEEP_GLB.exists(), f"Missing real sheep GLB: {SRC_SHEEP_GLB}"
    placements = [
        (-0.37, 1.48, 0.66,  0.10),
        ( 0.37, 1.54, 0.66, -0.12),
        ( 0.00, 2.38, 0.66,  0.06),
    ]
    ram_scale = 0.43
    deps = bpy.context.evaluated_depsgraph_get()

    for idx, (rx, ry, rz, yaw_delta) in enumerate(placements, start=1):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(SRC_SHEEP_GLB))
        added = [o for o in bpy.data.objects if o not in before]

        arm_obj: bpy.types.Object | None = None
        mesh_obj: bpy.types.Object | None = None
        for o in added:
            if o.name.startswith("Icosphere"):
                bpy.data.objects.remove(o, do_unlink=True)
            elif o.type == "ARMATURE":
                arm_obj = o
            elif o.type == "MESH":
                mesh_obj = o

        assert mesh_obj is not None, f"sheep-Geometry-mesh missing on import #{idx}"
        mesh_obj.name = f"Ram_Sheep_{idx}"
        for p in mesh_obj.data.polygons:
            p.use_smooth = True

        if arm_obj is not None:
            arm_obj.name = f"Ram_Armature_{idx}"
            arm_obj.location = (rx, ry, rz)
            arm_obj.scale = (ram_scale, ram_scale, ram_scale)
            arm_obj.rotation_euler.z += yaw_delta
            root_parent = arm_obj
        else:
            mesh_obj.location = (rx, ry, rz)
            mesh_obj.scale = (ram_scale, ram_scale, ram_scale)
            mesh_obj.rotation_euler.z += yaw_delta
            root_parent = mesh_obj

        bpy.context.view_layer.update()
        deps.update()
        esm = mesh_obj.evaluated_get(deps)
        me = esm.to_mesh()
        wpts = [esm.matrix_world @ v.co for v in me.vertices]
        esm.to_mesh_clear()

        min_y = min(p.y for p in wpts)
        max_z = max(p.z for p in wpts)
        front_top = [p for p in wpts if p.y < min_y + 0.26 and p.z > max_z - 0.30]
        if front_top:
            h_cx = sum(p.x for p in front_top) / len(front_top)
            h_cy = sum(p.y for p in front_top) / len(front_top)
            h_cz = max(p.z for p in front_top) - 0.055
        else:
            h_cx, h_cy, h_cz = rx, ry - 0.56, rz + 0.72

        bm_h = bmesh.new()
        for sx in (-1.0, 1.0):
            pts = [
                Vector((h_cx + sx * 0.06, h_cy + 0.05, h_cz + 0.01)),
                Vector((h_cx + sx * 0.16, h_cy + 0.10, h_cz + 0.06)),
                Vector((h_cx + sx * 0.22, h_cy + 0.01, h_cz - 0.03)),
                Vector((h_cx + sx * 0.19, h_cy - 0.08, h_cz - 0.11)),
                Vector((h_cx + sx * 0.13, h_cy - 0.10, h_cz - 0.06)),
            ]
            rads = [0.042, 0.036, 0.028, 0.018, 0.010]
            for hi in range(len(pts) - 1):
                add_cyl(bm_h, pts[hi], pts[hi + 1], rads[hi], rads[hi + 1], segs=10, mat_idx=0)

        hmesh = bpy.data.meshes.new(f"Ram_Horns_{idx}")
        bm_h.normal_update()
        bm_h.to_mesh(hmesh)
        bm_h.free()
        hobj = bpy.data.objects.new(f"Ram_Horns_{idx}", hmesh)
        bpy.context.scene.collection.objects.link(hobj)
        hobj.data.materials.append(mat_horn)
        if arm_obj is not None and "Head" in arm_obj.data.bones:
            # Parent horns directly to the ram's Head bone so they move 1:1 with breathing & head turns!
            pb_head = arm_obj.pose.bones["Head"]
            bone_world_m = arm_obj.matrix_world @ pb_head.matrix
            inv_head_m = bone_world_m.inverted()
            for v in hobj.data.vertices:
                v.co = inv_head_m @ v.co
            hobj.data.update()
            hobj.parent = arm_obj
            hobj.parent_type = "BONE"
            hobj.parent_bone = "Head"
            hobj.matrix_parent_inverse = Matrix.Identity(4)
            hobj.location = (0.0, 0.0, 0.0)
            hobj.rotation_euler = (0.0, 0.0, 0.0)
            hobj.scale = (1.0, 1.0, 1.0)
        else:
            hobj.parent = root_parent
            hobj.matrix_parent_inverse = root_parent.matrix_world.inverted()


def style_coachman(coach_arm: bpy.types.Object) -> Vector:
    """Unstick & seat the peaceful Coachman cleanly ON TOP OF the driver's bench (`Z_seat = 1.11`, feet on footboard `Z = 0.68`)."""
    import shutil
    COACHMAN_FACE_PATH.parent.mkdir(parents=True, exist_ok=True)
    ref_face = Path(r"C:\Users\user\.gemini\antigravity\brain\99e59076-409d-4ee4-b9e3-3abcd395c256\scratch\ref_SengokuFace_monk_clean.png")
    if ref_face.exists():
        shutil.copy2(ref_face, COACHMAN_FACE_PATH)

    # Detach cleanly from cavalry horse
    coach_arm.parent = None
    coach_arm.matrix_parent_inverse = Matrix.Identity(4)
    coach_arm.scale = (0.45, 0.45, 0.45)
    coach_arm.location = (0.0, 0.0, 0.0)

    # Set Idle frame so depsgraph reflects exact sitting/standing posture if animated
    if coach_arm.animation_data and coach_arm.animation_data.nla_tracks:
        for tr in coach_arm.animation_data.nla_tracks:
            tr.mute = (tr.name.lower() != "idle")
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()

    body = bpy.data.objects.get("Cube.021")
    head = bpy.data.objects.get("Cube.020")

    # Measure evaluated world Z bounds to place thighs right on Z=1.10 & head high & clear around Z=1.65..1.85!
    deps = bpy.context.evaluated_depsgraph_get()
    min_z = 999.0
    max_z = -999.0
    if body is not None:
        eb = body.evaluated_get(deps)
        me = eb.to_mesh()
        for v in me.vertices:
            wz = (eb.matrix_world @ v.co).z
            if wz < min_z:
                min_z = wz
            if wz > max_z:
                max_z = wz
        eb.to_mesh_clear()

    # Seat Coachman pelvis cleanly on bench top Z=1.08 with feet straddling footboard!
    hip_z = 1.0
    if "Biped_hip" in coach_arm.pose.bones or "hip" in coach_arm.pose.bones:
        hb_name = "hip" if "hip" in coach_arm.pose.bones else "Biped_hip"
        hb_eval = coach_arm.evaluated_get(deps).pose.bones[hb_name]
        hip_z = (coach_arm.matrix_world @ hb_eval.head).z
    dz = (1.24 - hip_z) if abs(hip_z) < 50.0 else 0.30
    coach_arm.location = (0.0, 0.14, dz)
    bpy.context.view_layer.update()

    # Re-mute off -> all tracks active
    if coach_arm.animation_data and coach_arm.animation_data.nla_tracks:
        for tr in coach_arm.animation_data.nla_tracks:
            tr.mute = False

    if body is not None:
        body.name = "Coachman_Body"
        mat_tunic = make_mat("Mat_CoachmanTunic", (0.20, 0.30, 0.22, 1.0), rough=0.78)
        mat_skin = make_mat("Mat_CoachmanSkin", (0.78, 0.64, 0.52, 1.0), rough=0.64)
        mat_trouser = make_mat("Mat_CoachmanTrousers", (0.18, 0.16, 0.14, 1.0), rough=0.82)
        body.data.materials.clear()
        body.data.materials.append(mat_tunic)
        body.data.materials.append(mat_skin)
        body.data.materials.append(mat_trouser)
        vg_names = {vg.index: vg.name for vg in body.vertex_groups}
        skin_bones = {"head", "neck", "hand_L", "hand_R", "finger_L", "finger_R", "prop-head"}
        leg_bones = {"thigh_L", "thigh_R", "leg_L", "leg_R", "foot_L", "foot_R"}
        v_slot = []
        for v in body.data.vertices:
            tb = max(v.groups, key=lambda g: g.weight).group if v.groups else -1
            bname = vg_names.get(tb, "")
            v_slot.append(1 if bname in skin_bones else (2 if bname in leg_bones else 0))
        for p in body.data.polygons:
            p.use_smooth = True
            counts = [0, 0, 0]
            for vi in p.vertices:
                counts[v_slot[vi]] += 1
            p.material_index = counts.index(max(counts))

    if head is not None:
        head.name = "Coachman_Head"
        mat_hskin = bpy.data.materials.new(name="Mat_CoachmanHeadSkin")
        mat_hskin.use_nodes = True
        bsdf = mat_hskin.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.78, 0.64, 0.52, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.62
            if COACHMAN_FACE_PATH.exists():
                tex = mat_hskin.node_tree.nodes.new("ShaderNodeTexImage")
                tex.image = bpy.data.images.load(str(COACHMAN_FACE_PATH), check_existing=True)
                mat_hskin.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        head.data.materials.clear()
        head.data.materials.append(mat_hskin)
        for p in head.data.polygons:
            p.use_smooth = True

    # Sculpt woven conical peasant straw hat (`Kasa`) right onto Coachman's prop-head bone
    mat_straw = make_mat("Mat_CoachmanStrawHat", (0.76, 0.64, 0.36, 1.0), rough=0.86)
    bm_k = bmesh.new()
    bmesh.ops.create_cone(bm_k, cap_ends=True, cap_tris=False, segments=20, radius1=0.62, radius2=0.04, depth=0.32)
    for v in bm_k.verts:
        v.co.z += 0.38
    for f in bm_k.faces:
        f.smooth = True
    hmesh = bpy.data.meshes.new("Coachman_StrawHat")
    bm_k.normal_update()
    bm_k.to_mesh(hmesh)
    bm_k.free()
    hat_obj = bpy.data.objects.new("Coachman_StrawHat", hmesh)
    bpy.context.scene.collection.objects.link(hat_obj)
    hat_obj.data.materials.append(mat_straw)
    hat_obj.parent = coach_arm
    hat_obj.parent_type = "BONE"
    hat_obj.parent_bone = "prop-head"
    hat_obj.location = (0.0, 0.12, 0.0)

    # Approximate Coachman hand height for reins attachment
    deps2 = bpy.context.evaluated_depsgraph_get()
    hand_pos = Vector((0.0, -0.02, 1.38))
    if "hand_R" in coach_arm.pose.bones:
        hb = coach_arm.evaluated_get(deps2).pose.bones["hand_R"]
        wp = coach_arm.matrix_world @ hb.head
        hand_pos = Vector((0.0, wp.y - 0.04, wp.z))
    print(f"[RamBombCart] Coachman dz={dz:.3f} hand_pos={tuple(round(x,3) for x in hand_pos)}", flush=True)
    return hand_pos


def build_grand_wagon_and_hay_dynamite(harness_pts: list[tuple[float, float, float]], hand_pos: Vector,
                                       mat_horn: bpy.types.Material, mat_tack: bpy.types.Material) -> None:
    m_wood = make_mat("Mat_CartWood", (0.35, 0.21, 0.11, 1.0), rough=0.80)          # 0
    m_iron = make_mat("Mat_CartIron", (0.15, 0.16, 0.18, 1.0), rough=0.45, metal=0.82) # 1
    m_burlap = make_mat("Mat_RiceSack", (0.74, 0.63, 0.44, 1.0), rough=0.90)        # 2
    m_hay = make_mat("Mat_HayStraw", (0.82, 0.69, 0.30, 1.0), rough=0.92)           # 3
    m_dyna = make_mat("Mat_HiddenDynamite", (0.86, 0.09, 0.08, 1.0), rough=0.42, emission=(0.45, 0.03, 0.02), em_strength=0.35) # 4
    m_rope = make_mat("Mat_HempRope", (0.58, 0.48, 0.30, 1.0), rough=0.88)          # 5
    m_fuse = make_mat("Mat_BlackFuse", (0.08, 0.07, 0.07, 1.0), rough=0.70)         # 6
    m_reins = make_mat("Mat_WagonReins", (0.20, 0.12, 0.08, 1.0), rough=0.62)       # 7

    mats = [m_wood, m_iron, m_burlap, m_hay, m_dyna, m_rope, m_fuse, m_reins]
    bm = bmesh.new()

    # 1. Draft Shafts framing BOTH pulling horses (`X = -0.96, 0.00, +0.96`), singletree & twin reins to horse bridles
    for sx in (-0.96, 0.00, 0.96):
        add_cyl(bm, Vector((sx, -2.18, 0.80)), Vector((sx * 0.88, 0.44, 0.62)), 0.038, 0.044, segs=8, mat_idx=0, smooth=False)
    add_cyl(bm, Vector((-0.98, -0.32, 0.64)), Vector((0.98, -0.32, 0.64)), 0.044, 0.044, segs=8, mat_idx=0, smooth=False)
    for hx in (-0.54, 0.54):
        for side_dx in (-0.22, 0.22):
            add_cyl(bm, Vector((hx + side_dx, -0.32, 0.64)), Vector((hx + side_dx, -1.94, 0.98)), 0.015, 0.015, segs=6, mat_idx=7)
    for rx, ry, rz in harness_pts:
        add_cyl(bm, Vector((rx * 0.22, hand_pos.y, hand_pos.z)), Vector((rx, ry, rz)), 0.014, 0.014, segs=6, mat_idx=7)

    # 2. Front Coachman Bench, Footboard & Spacious 4-Wheeled Merchant Wagon Cargo Bed (3 rams inside!)
    add_box(bm, Vector((0.0, 1.72, 0.60)), Vector((1.84, 2.98, 0.12)), mat_idx=0)
    add_box(bm, Vector((0.0, -0.02, 0.64)), Vector((1.34, 0.58, 0.08)), mat_idx=0)
    add_box(bm, Vector((0.0, 0.24, 1.02)), Vector((1.48, 0.44, 0.10)), mat_idx=0)
    add_box(bm, Vector((0.0, 0.46, 1.20)), Vector((1.48, 0.08, 0.28)), mat_idx=0)
    add_box(bm, Vector((0.0, 3.16, 0.92)), Vector((1.82, 0.08, 0.54)), mat_idx=0)
    for sx in (-0.88, 0.88):
        for rz in (0.76, 0.98, 1.20):
            add_box(bm, Vector((sx, 1.84, rz)), Vector((0.06, 2.66, 0.08)), mat_idx=0)
        for py in (0.54, 1.20, 1.86, 2.52, 3.14):
            add_box(bm, Vector((sx, py, 0.96)), Vector((0.08, 0.08, 0.66)), mat_idx=0)
    front_y, rear_y = 0.92, 2.68
    front_z, rear_z = 0.48, 0.54
    add_cyl(bm, Vector((-1.02, front_y, front_z)), Vector((1.02, front_y, front_z)), 0.048, 0.048, segs=8, mat_idx=1)
    add_cyl(bm, Vector((-1.02, rear_y, rear_z)), Vector((1.02, rear_y, rear_z)), 0.052, 0.052, segs=8, mat_idx=1)

    # 3. Rice Sacks tucked neatly behind bench + Low Hay Bedding under Rams + Subtle Hidden Red Dynamite
    add_sphere(bm, Vector((-0.52, 0.72, 0.82)), 0.19, scale=(1.05, 0.92, 0.78), mat_idx=2)
    add_sphere(bm, Vector((0.52, 0.72, 0.82)), 0.19, scale=(1.05, 0.92, 0.78), mat_idx=2)
    rng = random.Random(77)
    add_box(bm, Vector((0.0, 1.90, 0.72)), Vector((1.54, 2.15, 0.12)), mat_idx=3)
    for _ in range(16):
        hx = rng.uniform(-0.68, 0.68)
        hy = rng.uniform(0.95, 2.96)
        hz = rng.uniform(0.72, 0.84)
        add_sphere(bm, Vector((hx, hy, hz)), rng.uniform(0.14, 0.22), scale=(1.2, 1.1, 0.48), mat_idx=3)
    for bx, by, bz, yaw in ((0.56, 2.62, 0.86, 0.35), (-0.56, 2.64, 0.86, -0.28), (0.04, 2.98, 0.90, 0.12)):
        rot_m = Euler((0.10, 0.0, yaw), "XYZ").to_matrix()
        for ox, oz in ((-0.045, 0.0), (0.045, 0.0), (0.0, 0.055)):
            p0 = Vector((bx, by, bz)) + rot_m @ Vector((ox, -0.16, oz))
            p1 = Vector((bx, by, bz)) + rot_m @ Vector((ox, 0.16, oz))
            add_cyl(bm, p0, p1, 0.036, 0.036, segs=8, mat_idx=4)
        add_cyl(bm, Vector((bx, by, bz)) + rot_m @ Vector((0.0, -0.04, 0.01)),
                Vector((bx, by, bz)) + rot_m @ Vector((0.0, 0.04, 0.01)), 0.095, 0.095, segs=10, mat_idx=5)
        add_cyl(bm, Vector((bx, by, bz)) + rot_m @ Vector((0.0, 0.16, 0.02)),
                Vector((bx, by, bz)) + rot_m @ Vector((0.05, 0.26, 0.10)), 0.012, 0.008, segs=6, mat_idx=6)

    cmesh = bpy.data.meshes.new("RamCart_Body")
    bm.normal_update()
    bm.to_mesh(cmesh)
    bm.free()

    cart_obj = bpy.data.objects.new("RamCart_Body", cmesh)
    bpy.context.scene.collection.objects.link(cart_obj)
    for m in mats:
        cart_obj.data.materials.append(m)

    # 4. Team pennant banner on front corner post
    mat_team = make_mat("Mat_TeamCloth", (0.18, 0.36, 0.75, 1.0), rough=0.75)
    bm_t = bmesh.new()
    add_cyl(bm_t, Vector((-0.82, 0.50, 0.94)), Vector((-0.82, 0.50, 1.85)), 0.025, 0.020, segs=6, mat_idx=0, smooth=False)
    add_box(bm_t, Vector((-0.82, 0.70, 1.62)), Vector((0.03, 0.38, 0.32)), mat_idx=0)
    tmesh = bpy.data.meshes.new("RamCart_TeamCloth")
    bm_t.normal_update()
    bm_t.to_mesh(tmesh)
    bm_t.free()
    t_obj = bpy.data.objects.new("RamCart_TeamCloth", tmesh)
    bpy.context.scene.collection.objects.link(t_obj)
    t_obj.data.materials.append(mat_team)

    # 5. Four Large Spoked Oak-and-Iron Wheels (`Cart_Wheel_FL/FR/RL/RR`)
    create_wheel_mesh("Cart_Wheel_FL", Vector((-1.00, front_y, front_z)), 0.48, m_wood, m_iron)
    create_wheel_mesh("Cart_Wheel_FR", Vector((1.00, front_y, front_z)), 0.48, m_wood, m_iron)
    create_wheel_mesh("Cart_Wheel_RL", Vector((-1.02, rear_y, rear_z)), 0.54, m_wood, m_iron)
    create_wheel_mesh("Cart_Wheel_RR", Vector((1.02, rear_y, rear_z)), 0.54, m_wood, m_iron)


def export_clean_glb(coach_arm: bpy.types.Object) -> None:
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    for col in (bpy.data.materials, bpy.data.images, bpy.data.meshes):
        for item in list(col):
            if item.users == 0:
                col.remove(item)

    for arm in bpy.data.objects:
        if arm.type == "ARMATURE" and arm.animation_data:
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
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_skins=True,
        export_def_bones=False,
        export_rest_position_armature=True,
    )
    os.replace(tmp, OUT_GLB)
    print(f"[RamBombCart GLB] Exported -> {OUT_GLB} ({OUT_GLB.stat().st_size / 1024.0:.1f} KB)", flush=True)


def main() -> None:
    t0 = time.perf_counter()
    _arm, _meshes, _ = import_reference_glb(SRC_CAVALRY_GLB)
    coach_arm = bpy.data.objects.get("Biped_hip")
    horse_arm = bpy.data.objects.get("Horse_Armature_Horse_root")
    assert coach_arm is not None, "Coachman Biped_hip not found"

    # Detach Coachman before deleting samurai armor/weapons (KEEP Horse_Armature_Horse_root as Horse_Armature_L!)
    coach_arm.parent = None
    coach_arm.matrix_parent_inverse = Matrix.Identity(4)

    drop_names = {
        "Cavalry_OYoroiArmor", "Cav_Maedate", "Cav_Sashimono",
        "curved_dao", "Cylinder.012", "Icosphere", "Icosphere.001",
        "Kabuto_Maedate", "Sashimono_Pole",
    }
    for obj in list(bpy.data.objects):
        if obj.name in drop_names:
            bpy.data.objects.remove(obj, do_unlink=True)

    hand_pos = style_coachman(coach_arm)
    mat_horn = make_mat("Mat_RamHorn", (0.74, 0.56, 0.24, 1.0), rough=0.44, metal=0.18)
    mat_tack = make_mat("Mat_HorseLeatherTack", (0.20, 0.12, 0.08, 1.0), rough=0.58)
    harness_pts = harness_two_draft_horses(horse_arm, mat_tack)
    place_three_rams_in_cargo_bed(mat_horn, mat_tack)
    build_grand_wagon_and_hay_dynamite(harness_pts, hand_pos, mat_horn, mat_tack)

    export_clean_glb(coach_arm)
    print(f"[RamBombCart 2-Horse + 3-Rams-In-Bed Wagon] Completed in {time.perf_counter() - t0:.2f}s!", flush=True)


if __name__ == "__main__":
    main()
