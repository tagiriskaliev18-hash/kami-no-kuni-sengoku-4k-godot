class_name StanceSkeletonModifier
extends SkeletonModifier3D

# Executes strictly AFTER AnimationPlayer / AnimationTree and BEFORE GPU skinning.
# Supports:
# 1. Generic character-space additive Euler poses (foraging, butchering, non-katana stances, captive, bomb throw).
# 2. Analytic 2-Bone IK Two-Handed Katana Grip (ryote-mochi) across Idle, Walk, AND Run:
#    - Positions right hand cleanly in front of torso, aligns right wrist so curved_dao blade (+Z of prop-weapon_R)
#      points cleanly forward-upward clear of both forearms, and locks left hand onto the exact lower tsuka pommel!
# 3. Analytic 2-Bone IK Kyudo Archer Stance & Draw:
#    - Extends left bow arm cleanly toward target, draws right hand straight back to cheek/ear during aim,
#      snaps back on hanare release, and holds the vertical Daikyu comfortably during Idle/Walk/Run!

const BONE_ORDER := [
	"spine", "chest", "head",
	"shoulder_R", "arm_R", "forearm_R", "hand_R",
	"shoulder_L", "arm_L", "forearm_L", "hand_L",
]

# In unit_samurai / unit_daimyo / unit_tokugawa_hatamoto / unit_hero_onijutsu:
# curved_dao is attached to prop-weapon_R with transform rotating mesh +Y (blade) -> prop-weapon_R (0.0786, 0, 0.9969)
# and mesh +Z (edge) -> prop-weapon_R (0, -1, 0), origin at (0, 0.2397, 0).
const KATANA_BLADE_LOCAL := Vector3(0.0785865, 0.0, 0.996898)
const KATANA_EDGE_LOCAL := Vector3(0.0, -1.0, 0.0)
const KATANA_POMMEL_LOCAL := Vector3(0.0, 0.24, -0.34)

var pose_bones: Dictionary = {} # bone_name -> bone_idx
var bone_eulers: Dictionary = {} # bone_name -> Vector3 model-space (pitch_x, yaw_y, roll_z) radians
var pose_weight: float = 0.0

# --- Mode 2: Analytic 2-Bone IK Two-Handed Katana ---
var katana_ik_enabled: bool = false
var katana_ik_weight: float = 0.0
var katana_w_agg: float = 1.0
var katana_w_def: float = 0.0
var katana_w_stand: float = 0.0
var katana_moving: bool = false
var katana_walk_phase: float = 0.0

# --- Mode 3: Analytic 2-Bone IK Kyudo Archer ---
var kyudo_ik_enabled: bool = false
var kyudo_ik_weight: float = 0.0
var kyudo_draw_t: float = 0.0
var kyudo_release_t: float = 0.0
var kyudo_active_shot: bool = false
var kyudo_moving: bool = false
var kyudo_walk_phase: float = 0.0
var kyudo_tremble: float = 0.0


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return

	if katana_ik_enabled and katana_ik_weight > 0.004:
		_apply_katana_two_hand_ik(skel, clampf(katana_ik_weight, 0.0, 1.0))
		return

	if kyudo_ik_enabled and kyudo_ik_weight > 0.004:
		_apply_kyudo_archer_ik(skel, clampf(kyudo_ik_weight, 0.0, 1.0))
		return

	if pose_weight <= 0.004 or bone_eulers.is_empty():
		return
	_apply_euler_dict(skel, bone_eulers, pose_weight)


func _apply_euler_dict(skel: Skeleton3D, eulers: Dictionary, weight: float) -> void:
	for bname in BONE_ORDER:
		if not eulers.has(bname) or not pose_bones.has(bname):
			continue
		var idx: int = int(pose_bones[bname])
		var eul: Vector3 = (eulers[bname] as Vector3) * weight
		if eul.length_squared() < 0.000001:
			continue
		_apply_model_space_delta_rotation(skel, idx, _euler_to_model_quat(eul))


static func _euler_to_model_quat(eul: Vector3) -> Quaternion:
	return (
		Quaternion(Vector3.UP, eul.y)
		* Quaternion(Vector3.RIGHT, eul.x)
		* Quaternion(Vector3.BACK, eul.z)
	).normalized()


static func _apply_model_space_delta_rotation(skel: Skeleton3D, bone_idx: int, q_model: Quaternion) -> void:
	var parent_idx := skel.get_bone_parent(bone_idx)
	var parent_q := Quaternion.IDENTITY
	if parent_idx >= 0:
		parent_q = skel.get_bone_global_pose(parent_idx).basis.orthonormalized().get_rotation_quaternion()
	var base_q := skel.get_bone_pose_rotation(bone_idx)
	var local_delta := (parent_q.inverse() * q_model * parent_q).normalized()
	skel.set_bone_pose_rotation(bone_idx, (local_delta * base_q).normalized())


static func _shortest_arc_quat(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	var f := from_dir.normalized()
	var t := to_dir.normalized()
	if f.length_squared() < 0.0001 or t.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	var d := clampf(f.dot(t), -1.0, 1.0)
	if d > 0.99995:
		return Quaternion.IDENTITY
	if d < -0.9995:
		var ortho := Vector3.UP if absf(f.y) < 0.9 else Vector3.RIGHT
		var axis := f.cross(ortho).normalized()
		return Quaternion(axis, PI)
	var ax := f.cross(t)
	return Quaternion(ax.x, ax.y, ax.z, 1.0 + d).normalized()


static func _solve_two_bone_ik(
	skel: Skeleton3D,
	upper_idx: int,
	lower_idx: int,
	end_idx: int,
	target_pos: Vector3,
	pole_pos: Vector3,
	weight: float
) -> void:
	if upper_idx < 0 or lower_idx < 0 or end_idx < 0 or weight <= 0.001:
		return

	var p_sh: Vector3 = skel.get_bone_global_pose(upper_idx).origin
	var p_el: Vector3 = skel.get_bone_global_pose(lower_idx).origin
	var p_wr: Vector3 = skel.get_bone_global_pose(end_idx).origin

	var l1 := p_sh.distance_to(p_el)
	var l2 := p_el.distance_to(p_wr)
	if l1 < 0.01 or l2 < 0.01:
		return

	var to_tgt := target_pos - p_sh
	var raw_d := to_tgt.length()
	if raw_d < 0.001:
		return

	var min_d := absf(l1 - l2) + 0.04
	var max_d := (l1 + l2) * 0.985
	var d := clampf(raw_d, min_d, max_d)
	var dir_t := to_tgt / raw_d

	# Build bend plane normal using pole_pos
	var to_pole := pole_pos - p_sh
	var bend_dir := to_pole - dir_t * to_pole.dot(dir_t)
	if bend_dir.length_squared() < 0.0001:
		bend_dir = Vector3.DOWN - dir_t * Vector3.DOWN.dot(dir_t)
	if bend_dir.length_squared() < 0.0001:
		bend_dir = Vector3.RIGHT
	bend_dir = bend_dir.normalized()

	# Law of cosines for shoulder angle alpha
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var desired_el := p_sh + dir_t * (l1 * cos_a) + bend_dir * (l1 * sin_a)
	var desired_wr := p_sh + dir_t * d

	# 1. Rotate upper arm so (p_sh -> p_el) aligns with (p_sh -> desired_el)
	var cur_u_dir := (p_el - p_sh).normalized()
	var tgt_u_dir := (desired_el - p_sh).normalized()
	var q_u := _shortest_arc_quat(cur_u_dir, tgt_u_dir)
	var q_u_w := Quaternion.IDENTITY.slerp(q_u, weight).normalized()
	_apply_model_space_delta_rotation(skel, upper_idx, q_u_w)

	# 2. Re-read elbow & wrist after upper arm rotated, then rotate forearm so (p_el2 -> p_wr2) aligns with (p_el2 -> desired_wr)
	var p_el2: Vector3 = skel.get_bone_global_pose(lower_idx).origin
	var p_wr2: Vector3 = skel.get_bone_global_pose(end_idx).origin
	var cur_l_dir := (p_wr2 - p_el2).normalized()
	var tgt_l_dir := (desired_wr - p_el2).normalized()
	var q_l := _shortest_arc_quat(cur_l_dir, tgt_l_dir)
	var q_l_w := Quaternion.IDENTITY.slerp(q_l, weight).normalized()
	_apply_model_space_delta_rotation(skel, lower_idx, q_l_w)


func _apply_katana_two_hand_ik(skel: Skeleton3D, w: float) -> void:
	var chest_idx: int = int(pose_bones.get("chest", -1))
	var arm_r_idx: int = int(pose_bones.get("arm_R", -1))
	var fore_r_idx: int = int(pose_bones.get("forearm_R", -1))
	var hand_r_idx: int = int(pose_bones.get("hand_R", -1))
	var arm_l_idx: int = int(pose_bones.get("arm_L", -1))
	var fore_l_idx: int = int(pose_bones.get("forearm_L", -1))
	var hand_l_idx: int = int(pose_bones.get("hand_L", -1))
	if chest_idx < 0 or arm_r_idx < 0 or fore_r_idx < 0 or hand_r_idx < 0 or arm_l_idx < 0 or fore_l_idx < 0 or hand_l_idx < 0:
		return

	var prop_idx: int = int(pose_bones.get("prop-weapon_R", pose_bones.get("weapon_R", -1)))

	# 1. Subtle samurai torso turn & poise (smaller during walk/run so leg stride stays crisp!)
	var torso_mul := 0.24 if katana_moving else 1.0
	var def_w := 0.0 if katana_moving else katana_w_def
	var stand_w := 0.0 if katana_moving else katana_w_stand
	var agg_w := 1.0 if katana_moving else katana_w_agg
	var w_sum := def_w + stand_w + agg_w
	if w_sum > 0.001:
		def_w /= w_sum
		stand_w /= w_sum
		agg_w /= w_sum
	else:
		agg_w = 1.0

	var torso_eulers := {
		"spine": (Vector3(-0.03, 0.16, 0.0) * def_w + Vector3(0.08, -0.14, 0.0) * agg_w + Vector3(0.0, -0.06, 0.0) * stand_w) * torso_mul,
		"chest": (Vector3(-0.02, 0.10, 0.0) * def_w + Vector3(0.06, -0.10, 0.0) * agg_w + Vector3(0.0, -0.04, 0.0) * stand_w) * torso_mul,
		"head": (Vector3(0.0, -0.22, 0.0) * def_w + Vector3(-0.06, 0.22, 0.0) * agg_w + Vector3(0.0, 0.08, 0.0) * stand_w) * torso_mul,
	}
	_apply_euler_dict(skel, torso_eulers, w)

	# 2. Compute authentic Kenjutsu target hand_R position & blade direction in Skeleton3D space (+X left, +Y up, +Z forward)
	var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
	var stride_sway := Vector3.ZERO
	if katana_moving:
		stride_sway = Vector3(
			sin(katana_walk_phase) * 0.055,
			absf(cos(katana_walk_phase)) * 0.045 - 0.02,
			cos(katana_walk_phase) * 0.028
		)

	# Aggressive / Walk-Run: Chudan-no-Kamae (hands centered before solar plexus, blade aiming forward & up at enemy throat!)
	var hand_r_agg := chest_pos + Vector3(-0.08, -0.26, 0.74) + stride_sway
	var blade_agg := Vector3(0.09, 0.62, 0.78).normalized()
	# Defensive: Jodan / Hasso-no-Kamae (hands raised high, blade poised cleanly overhead-forward!)
	var hand_r_def := chest_pos + Vector3(-0.16, 0.26, 0.56)
	var blade_def := Vector3(0.24, 0.88, 0.41).normalized()
	# Stand Ground: Gedan-no-Kamae (poised lower guard, blade angled forward cleanly clear of thighs!)
	var hand_r_stand := chest_pos + Vector3(-0.07, -0.36, 0.68)
	var blade_stand := Vector3(0.06, 0.24, 0.97).normalized()

	var target_hand_r := hand_r_agg * agg_w + hand_r_def * def_w + hand_r_stand * stand_w
	var desired_blade := (blade_agg * agg_w + blade_def * def_w + blade_stand * stand_w).normalized()

	# 3. Solve 2-Bone IK for Right Arm (arm_R -> forearm_R -> hand_R)
	var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
	var pole_r := p_sh_r + Vector3(-0.92, -0.45, -0.18)
	_solve_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, target_hand_r, pole_r, w)

	# 4. Orient Right Wrist (hand_R) so curved_dao blade axis points EXACTLY along desired_blade
	#    with cutting edge (ha) facing cleanly UPWARD-FORWARD (never clipping into either forearm or torso!)
	if prop_idx >= 0:
		var prop_xf: Transform3D = skel.get_bone_global_pose(prop_idx)
		var prop_b: Basis = prop_xf.basis.orthonormalized()
		var cur_blade: Vector3 = (prop_b * KATANA_BLADE_LOCAL).normalized()
		var cur_edge_raw: Vector3 = (prop_b * KATANA_EDGE_LOCAL).normalized()
		var cur_edge: Vector3 = (cur_edge_raw - cur_blade * cur_edge_raw.dot(cur_blade)).normalized()
		if cur_edge.length_squared() < 0.001:
			cur_edge = Vector3.UP
		var cur_side: Vector3 = cur_edge.cross(cur_blade).normalized()
		var cur_basis := Basis(cur_side, cur_edge, cur_blade)

		# Cutting edge (ha = -Y in prop-weapon_R) faces FORWARD-DOWNWARD toward the enemy;
		# curved spine (mune = +Y) & kissaki sweep cleanly up-back toward the wielder!
		var edge_down_ref := Vector3.DOWN if absf(desired_blade.y) < 0.94 else Vector3.FORWARD
		var tgt_side: Vector3 = edge_down_ref.cross(desired_blade).normalized()
		var tgt_edge: Vector3 = desired_blade.cross(tgt_side).normalized()
		var tgt_basis := Basis(tgt_side, tgt_edge, desired_blade)

		var q_wrist := (tgt_basis * cur_basis.inverse()).get_rotation_quaternion().normalized()
		var q_wrist_w := Quaternion.IDENTITY.slerp(q_wrist, w).normalized()
		_apply_model_space_delta_rotation(skel, hand_r_idx, q_wrist_w)

	# 5. Compute exact live lower hilt pommel (kashira) from updated prop-weapon_R pose and lock Left Hand onto it via 2-Bone IK!
	var pommel_pos: Vector3
	if prop_idx >= 0:
		var updated_prop_xf: Transform3D = skel.get_bone_global_pose(prop_idx)
		pommel_pos = updated_prop_xf * KATANA_POMMEL_LOCAL
	else:
		var hr_pos: Vector3 = skel.get_bone_global_pose(hand_r_idx).origin
		pommel_pos = hr_pos - desired_blade * 0.34

	var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
	var pole_l := p_sh_l + Vector3(0.92, -0.45, -0.18)
	_solve_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, pommel_pos, pole_l, w)

	# 6. Gently align Left Wrist so left hand fingers wrap naturally around the lower tsuka
	var hl_xf: Transform3D = skel.get_bone_global_pose(hand_l_idx)
	var hr_now: Vector3 = skel.get_bone_global_pose(hand_r_idx).origin
	var hilt_dir := (hr_now - hl_xf.origin).normalized()
	if hilt_dir.length_squared() > 0.001:
		var cur_hl_y := hl_xf.basis.orthonormalized().y.normalized()
		var q_hl := _shortest_arc_quat(cur_hl_y, hilt_dir)
		_apply_model_space_delta_rotation(skel, hand_l_idx, Quaternion.IDENTITY.slerp(q_hl, w * 0.45).normalized())


func _apply_kyudo_archer_ik(skel: Skeleton3D, w: float) -> void:
	var chest_idx: int = int(pose_bones.get("chest", -1))
	var arm_r_idx: int = int(pose_bones.get("arm_R", -1))
	var fore_r_idx: int = int(pose_bones.get("forearm_R", -1))
	var hand_r_idx: int = int(pose_bones.get("hand_R", -1))
	var arm_l_idx: int = int(pose_bones.get("arm_L", -1))
	var fore_l_idx: int = int(pose_bones.get("forearm_L", -1))
	var hand_l_idx: int = int(pose_bones.get("hand_L", -1))
	if chest_idx < 0 or arm_r_idx < 0 or fore_r_idx < 0 or hand_r_idx < 0 or arm_l_idx < 0 or fore_l_idx < 0 or hand_l_idx < 0:
		return

	var draw_t := clampf(kyudo_draw_t, 0.0, 1.0)
	var rel_t := clampf(kyudo_release_t, 0.0, 1.0)
	var hanare := sin(minf(1.0, rel_t * 2.2) * PI) if (kyudo_active_shot and rel_t > 0.001) else 0.0

	if kyudo_active_shot:
		# Classic sideways Japanese Kyudo archery stance: torso turned ~36 deg right, head looking straight forward along arrow!
		var torso_e := {
			"spine": Vector3(0.03 * draw_t, -0.34 * draw_t - 0.12 * hanare, 0.0),
			"chest": Vector3(-0.02 * draw_t, -0.26 * draw_t - 0.08 * hanare, 0.0),
			"head": Vector3(-0.02 * draw_t, 0.56 * draw_t + 0.18 * hanare, 0.0),
		}
		_apply_euler_dict(skel, torso_e, w)

		var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
		# Left bow arm extends straight out forward aiming the tall vertical Japanese Yumi bow at the enemy!
		var bow_hand_tgt := chest_pos + Vector3(0.16 + kyudo_tremble, 0.14, 1.06)
		var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
		var pole_l := p_sh_l + Vector3(0.75, -0.55, 0.10)
		_solve_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, bow_hand_tgt, pole_l, w)

		# Right drawing hand starts near bowstring, pulls smoothly straight back to right cheek/ear, then snaps back on hanare release!
		var draw_start := chest_pos + Vector3(0.04, 0.14, 0.82)
		var draw_full := chest_pos + Vector3(-0.24, 0.22 + kyudo_tremble, 0.12)
		var draw_release := chest_pos + Vector3(-0.46, 0.16, -0.16)
		var right_hand_tgt := draw_start.lerp(draw_full, draw_t).lerp(draw_release, hanare)
		var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
		# High elbow pole for classic Kyudo draw!
		var pole_r := p_sh_r + Vector3(-0.95, 0.35, -0.45)
		_solve_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, right_hand_tgt, pole_r, w)
	else:
		# Idle / Marching archer: carries vertical Yumi bow cleanly in left hand at side-front, relaxed ready right hand!
		var sway := Vector3(0.0, sin(kyudo_walk_phase * 2.0) * 0.04, sin(kyudo_walk_phase) * 0.08) if kyudo_moving else Vector3.ZERO
		if not kyudo_moving:
			_apply_euler_dict(skel, {
				"spine": Vector3(0.03, -0.14, 0.0),
				"chest": Vector3(0.02, -0.10, 0.0),
				"head": Vector3(0.0, 0.20, 0.0),
			}, w * 0.85)
		var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
		var bow_carry := chest_pos + Vector3(0.42, -0.24, 0.48) + sway
		var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
		_solve_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, bow_carry, p_sh_l + Vector3(0.95, -0.45, -0.25), w)

		var right_carry := chest_pos + Vector3(-0.34, -0.34, 0.32) - sway * 0.85
		var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
		_solve_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, right_carry, p_sh_r + Vector3(-0.95, -0.45, -0.25), w * (0.55 if kyudo_moving else 0.85))
