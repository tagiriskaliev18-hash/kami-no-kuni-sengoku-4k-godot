class_name StanceSkeletonModifier
extends SkeletonModifier3D

# Executes strictly AFTER AnimationPlayer / AnimationTree and BEFORE GPU skinning.
# Supports:
# 0. Skeleton-Space Attack/Idle Hip & Spine Stabilizer (`attack_stabilize_weight`):
#    - Clamps baked sideways hip yaw (~±12.5 deg) & crooked roll (~±8 deg) in GLB Attack/Idle clips
#      while keeping forward lunge pitch and full arm strike arcs 100% intact.
# 1. Generic character-space additive Euler poses (foraging, butchering, captive, bomb throw).
# 2. Dedicated Palm-Center Analytic 2-Bone IK Weapon Grips (`grip_mode`):
#    - 1 = katana (Samurai, Daimyo, Tokugawa Hatamoto — ryote-mochi 2-hand hilt lock)
#    - 2 = polearm (Ashigaru yari+shield guard; Sohei naginata & Yamabushi shakujo 2-hand shaft lock)
#    - 3 = arquebus (Teppo & Oda Tanegashima — horizontal aim with left palm on forend +0.44m ahead)
#    - 4 = dual_blade (Shinobi & Iga Jonin — crouched twin wakizashi guard)
#    - 5 = cavalry (Kiba Cavalry, Takeda Akazonae, Shumon Rider — raised charging tachi + left hand on reins)
# 3. Analytic 2-Bone Palm IK Kyudo Archer Stance & Draw.

const BONE_ORDER := [
	"spine", "chest", "head",
	"shoulder_R", "arm_R", "forearm_R", "hand_R",
	"shoulder_L", "arm_L", "forearm_L", "hand_L",
]

# Weapon local axes inside prop-weapon_R / prop-weapon_L after zeroing bogus Y offsets:
# - Katana / Yari / Cavalry curved_dao: mesh +Y (blade/shaft) -> prop-weapon_R (0.0786, 0, 0.9969), mesh +Z (edge) -> (0, -1, 0)
# - Teppo_Arquebus (re-oriented): mesh +Z (barrel) -> prop-weapon_R (0.0786, 0, 0.9969), mesh +Y (top sight) -> (0, 1, 0)
# - Sohei_Naginata / Yamabushi_Shakujo: mesh +Y (shaft) -> prop-weapon_R (0, 0, 1)
# - Shinobi left blade curved_dao_001: mesh +Y (blade) -> prop-weapon_L (-0.0935, 0, 0.9956)
const KATANA_BLADE_LOCAL := Vector3(0.0785865, 0.0, 0.996898)
const KATANA_EDGE_LOCAL := Vector3(0.0, -1.0, 0.0)
const KATANA_POMMEL_LOCAL := Vector3(0.0, -0.02, -0.26)
const LEFT_BLADE_LOCAL := Vector3(-0.0934733, 0.0, 0.995625)
const POLEARM_Z_LOCAL := Vector3(0.0, 0.0, 1.0)
const ARQUEBUS_FOREND_DIST := 0.44

var pose_bones: Dictionary = {} # bone_name -> bone_idx
var bone_eulers: Dictionary = {} # bone_name -> Vector3 model-space (pitch_x, yaw_y, roll_z) radians
var pose_weight: float = 0.0

# --- Hip/Spine Attack & Idle Stabilizer ---
var attack_stabilize_weight: float = 0.0

# --- Mode 2: Dedicated Palm-Center 2-Bone IK Weapon Grips ---
var grip_mode: int = 0 # 0=none, 1=katana, 2=polearm, 3=arquebus, 4=dual_blade, 5=cavalry
var grip_weight: float = 0.0
var grip_has_shield: bool = false
var grip_polearm_pure_z: bool = false
var grip_weapon_scale: float = 1.0
var grip_aiming: bool = false

# Backward-compatible katana / stance aliases (driven by WorldController)
var katana_ik_enabled: bool = false
var katana_ik_weight: float = 0.0
var katana_w_agg: float = 1.0
var katana_w_def: float = 0.0
var katana_w_stand: float = 0.0
var katana_moving: bool = false
var katana_run_blend: float = 0.0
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

# Auto-measured rest-pose local offsets from hand_R -> prop-weapon_R and hand_L -> prop-weapon_L
var _palm_offsets_measured: bool = false
var _palm_offset_r: Vector3 = Vector3(0.0, 0.08, 0.0)
var _palm_offset_l: Vector3 = Vector3(0.0, 0.08, 0.0)


func _ensure_palm_offsets(skel: Skeleton3D) -> void:
	if _palm_offsets_measured:
		return
	_palm_offsets_measured = true
	var hand_r_idx: int = int(pose_bones.get("hand_R", skel.find_bone("hand_R")))
	var hand_l_idx: int = int(pose_bones.get("hand_L", skel.find_bone("hand_L")))
	var prop_r_idx: int = int(pose_bones.get("prop-weapon_R", pose_bones.get("weapon_R", -1)))
	if prop_r_idx < 0:
		prop_r_idx = skel.find_bone("prop-weapon_R")
		if prop_r_idx < 0:
			prop_r_idx = skel.find_bone("weapon_R")
		if prop_r_idx >= 0:
			pose_bones["prop-weapon_R"] = prop_r_idx
	var prop_l_idx: int = int(pose_bones.get("prop-weapon_L", pose_bones.get("weapon_L", -1)))
	if prop_l_idx < 0:
		prop_l_idx = skel.find_bone("prop-weapon_L")
		if prop_l_idx < 0:
			prop_l_idx = skel.find_bone("weapon_L")
		if prop_l_idx >= 0:
			pose_bones["prop-weapon_L"] = prop_l_idx
	if not pose_bones.has("hip"):
		var hi := skel.find_bone("hip")
		if hi >= 0:
			pose_bones["hip"] = hi

	var measured_r := false
	if hand_r_idx >= 0 and prop_r_idx >= 0:
		var hr_rest := skel.get_bone_global_rest(hand_r_idx)
		var pr_rest := skel.get_bone_global_rest(prop_r_idx)
		var off_r := hr_rest.affine_inverse() * pr_rest.origin
		if off_r.length() > 0.002 and off_r.length() < 0.45:
			_palm_offset_r = off_r
			measured_r = true

	var measured_l := false
	if hand_l_idx >= 0 and prop_l_idx >= 0:
		var hl_rest := skel.get_bone_global_rest(hand_l_idx)
		var pl_rest := skel.get_bone_global_rest(prop_l_idx)
		var off_l := hl_rest.affine_inverse() * pl_rest.origin
		if off_l.length() > 0.002 and off_l.length() < 0.45:
			_palm_offset_l = off_l
			measured_l = true

	if not measured_l and measured_r:
		_palm_offset_l = Vector3(-_palm_offset_r.x, _palm_offset_r.y, _palm_offset_r.z)
	elif not measured_r and measured_l:
		_palm_offset_r = Vector3(-_palm_offset_l.x, _palm_offset_l.y, _palm_offset_l.z)


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return

	_ensure_palm_offsets(skel)

	# 1. Kyudo archer stance intentionally turns torso ~36 deg sideways — bypass attack stabilizer!
	if kyudo_ik_enabled and kyudo_ik_weight > 0.004:
		_apply_kyudo_archer_ik(skel, clampf(kyudo_ik_weight, 0.0, 1.0))
		return

	# 2. Apply Hip & Spine Twist Stabilizer BEFORE arm IK so attacks & idle aim stay cleanly forward!
	if attack_stabilize_weight > 0.004:
		_apply_attack_stabilizer(skel, clampf(attack_stabilize_weight, 0.0, 1.0))

	# 3. Dedicated Palm-Center Weapon Grip Modes (1=katana, 2=polearm, 3=arquebus, 4=dual_blade, 5=cavalry)
	var eff_mode := grip_mode
	var eff_weight := grip_weight
	if eff_mode == 0 and katana_ik_enabled and katana_ik_weight > 0.004:
		eff_mode = 1
		eff_weight = katana_ik_weight

	if eff_mode > 0 and eff_weight > 0.004:
		var w := clampf(eff_weight, 0.0, 1.0)
		match eff_mode:
			1:
				_apply_katana_two_hand_ik(skel, w)
			2:
				_apply_polearm_ik(skel, w)
			3:
				_apply_arquebus_ik(skel, w)
			4:
				_apply_dual_blade_ik(skel, w)
			5:
				_apply_cavalry_ik(skel, w)
		return

	# 4. Generic additive Euler poses (foraging, butchering, captive, bomb throw)
	if pose_weight <= 0.004 or bone_eulers.is_empty():
		return
	_apply_euler_dict(skel, bone_eulers, pose_weight)


func _apply_attack_stabilizer(skel: Skeleton3D, w: float) -> void:
	# Measure hip rotation delta in Skeleton3D model space (+Y up, +Z forward) relative to rest pose.
	# Clamp sideways yaw to [-0.22, +0.22] (~+-12.5 deg) and lateral roll to [-0.14, +0.14] (~+-8 deg),
	# leaving forward pitch & full arm strike arcs 100% intact!
	var hip_idx: int = int(pose_bones.get("hip", -1))
	if hip_idx >= 0:
		var rest_g_q := skel.get_bone_global_rest(hip_idx).basis.orthonormalized().get_rotation_quaternion()
		var cur_g_q := skel.get_bone_global_pose(hip_idx).basis.orthonormalized().get_rotation_quaternion()
		var q_delta := (cur_g_q * rest_g_q.inverse()).normalized()
		var eul := Basis(q_delta).get_euler(EULER_ORDER_YXZ)
		var clamped_eul := Vector3(
			eul.x,
			clampf(eul.y, -0.22, 0.22),
			clampf(eul.z, -0.14, 0.14)
		)
		if absf(eul.y - clamped_eul.y) > 0.005 or absf(eul.z - clamped_eul.z) > 0.005:
			var q_clamped := Basis.from_euler(clamped_eul, EULER_ORDER_YXZ).get_rotation_quaternion()
			var q_corr := (q_clamped * q_delta.inverse()).normalized()
			_apply_model_space_delta_rotation(skel, hip_idx, Quaternion.IDENTITY.slerp(q_corr, w).normalized())

	# Gently stabilize excessive baked lateral roll & sideways twist on spine (keeps forward strike pitch!)
	var spine_idx: int = int(pose_bones.get("spine", -1))
	if spine_idx >= 0:
		var rest_s_q := skel.get_bone_global_rest(spine_idx).basis.orthonormalized().get_rotation_quaternion()
		var cur_s_q := skel.get_bone_global_pose(spine_idx).basis.orthonormalized().get_rotation_quaternion()
		var q_s_delta := (cur_s_q * rest_s_q.inverse()).normalized()
		var s_eul := Basis(q_s_delta).get_euler(EULER_ORDER_YXZ)
		var s_clamped := Vector3(
			s_eul.x,
			clampf(s_eul.y, -0.26, 0.26),
			clampf(s_eul.z, -0.14, 0.14)
		)
		if absf(s_eul.y - s_clamped.y) > 0.005 or absf(s_eul.z - s_clamped.z) > 0.005:
			var q_sc := Basis.from_euler(s_clamped, EULER_ORDER_YXZ).get_rotation_quaternion()
			var q_scorr := (q_sc * q_s_delta.inverse()).normalized()
			_apply_model_space_delta_rotation(skel, spine_idx, Quaternion.IDENTITY.slerp(q_scorr, w * 0.80).normalized())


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


static func _solve_palm_two_bone_ik(
	skel: Skeleton3D,
	upper_idx: int,
	lower_idx: int,
	hand_idx: int,
	desired_palm_pos: Vector3,
	palm_local_offset: Vector3,
	pole_pos: Vector3,
	weight: float
) -> void:
	if upper_idx < 0 or lower_idx < 0 or hand_idx < 0 or weight <= 0.001:
		return
	# Pass 1: Offset target from palm center back to wrist using current hand orientation
	var hand_b: Basis = skel.get_bone_global_pose(hand_idx).basis.orthonormalized()
	var wrist_target := desired_palm_pos - hand_b * palm_local_offset
	_solve_two_bone_ik(skel, upper_idx, lower_idx, hand_idx, wrist_target, pole_pos, weight)
	# Pass 2: Refine with post-IK hand basis so fingers wrap DEAD-CENTER around the weapon grip!
	if weight > 0.25 and palm_local_offset.length_squared() > 0.0001:
		var hand_b2: Basis = skel.get_bone_global_pose(hand_idx).basis.orthonormalized()
		var wrist_target2 := desired_palm_pos - hand_b2 * palm_local_offset
		_solve_two_bone_ik(skel, upper_idx, lower_idx, hand_idx, wrist_target2, pole_pos, weight)


static func _orient_weapon_hand(
	skel: Skeleton3D,
	hand_idx: int,
	prop_idx: int,
	local_axis: Vector3,
	local_up_or_edge: Vector3,
	desired_axis: Vector3,
	desired_up_ref: Vector3,
	w: float
) -> void:
	if hand_idx < 0 or prop_idx < 0 or w <= 0.001:
		return
	var prop_xf: Transform3D = skel.get_bone_global_pose(prop_idx)
	var prop_b: Basis = prop_xf.basis.orthonormalized()
	var cur_fwd: Vector3 = (prop_b * local_axis).normalized()
	var cur_up_raw: Vector3 = (prop_b * local_up_or_edge).normalized()
	var cur_up: Vector3 = (cur_up_raw - cur_fwd * cur_up_raw.dot(cur_fwd))
	if cur_up.length_squared() < 0.001:
		cur_up = Vector3.UP - cur_fwd * Vector3.UP.dot(cur_fwd)
	if cur_up.length_squared() < 0.001:
		cur_up = Vector3.RIGHT
	cur_up = cur_up.normalized()
	var cur_side: Vector3 = cur_up.cross(cur_fwd).normalized()
	var cur_basis := Basis(cur_side, cur_up, cur_fwd)

	var tgt_fwd := desired_axis.normalized()
	var ref_v := desired_up_ref
	if absf(ref_v.normalized().dot(tgt_fwd)) > 0.94:
		ref_v = Vector3.FORWARD if absf(tgt_fwd.z) < 0.9 else Vector3.RIGHT
	var tgt_side: Vector3 = ref_v.cross(tgt_fwd).normalized()
	var tgt_up: Vector3 = tgt_fwd.cross(tgt_side).normalized()
	var tgt_basis := Basis(tgt_side, tgt_up, tgt_fwd)

	var q_wrist := (tgt_basis * cur_basis.inverse()).get_rotation_quaternion().normalized()
	var q_wrist_w := Quaternion.IDENTITY.slerp(q_wrist, w).normalized()
	_apply_model_space_delta_rotation(skel, hand_idx, q_wrist_w)


func _get_normalized_stance_weights(moving: bool) -> Vector3:
	var def_w := 0.0 if moving else katana_w_def
	var stand_w := 0.0 if moving else katana_w_stand
	var agg_w := 1.0 if moving else katana_w_agg
	var w_sum := def_w + stand_w + agg_w
	if w_sum > 0.001:
		return Vector3(agg_w / w_sum, def_w / w_sum, stand_w / w_sum)
	return Vector3(1.0, 0.0, 0.0)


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
	var run_t: float = clampf(katana_run_blend, 0.0, 1.0)
	if run_t <= 0.001 and katana_moving:
		run_t = 1.0
	var stand_factor := 1.0 - run_t
	var sw := _get_normalized_stance_weights(false)
	var agg_w := sw.x; var def_w := sw.y; var stand_w := sw.z

	var stand_spine := Vector3(-0.03, 0.16, 0.0) * def_w + Vector3(0.08, -0.14, 0.0) * agg_w + Vector3(0.0, -0.06, 0.0) * stand_w
	var stand_chest := Vector3(-0.02, 0.10, 0.0) * def_w + Vector3(0.06, -0.10, 0.0) * agg_w + Vector3(0.0, -0.04, 0.0) * stand_w
	var stand_head := Vector3(0.0, -0.22, 0.0) * def_w + Vector3(-0.06, 0.22, 0.0) * agg_w + Vector3(0.0, 0.08, 0.0) * stand_w

	var run_spine := Vector3(0.26, sin(katana_walk_phase) * 0.11, cos(katana_walk_phase) * 0.035)
	var run_chest := Vector3(0.16, -0.16 + sin(katana_walk_phase) * 0.08, 0.0)
	var run_head := Vector3(-0.26, 0.14, 0.0)

	var torso_eulers := {
		"spine": stand_spine.lerp(run_spine, run_t),
		"chest": stand_chest.lerp(run_chest, run_t),
		"head": stand_head.lerp(run_head, run_t),
	}
	_apply_euler_dict(skel, torso_eulers, w)

	var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin

	# Standing Two-Handed Kamae: Chudan (agg), Jodan/Hasso (def), Gedan (stand ground)
	var palm_r_agg := chest_pos + Vector3(-0.08, -0.24, 0.72)
	var blade_agg := Vector3(0.09, 0.62, 0.78).normalized()
	var palm_r_def := chest_pos + Vector3(-0.16, 0.26, 0.56)
	var blade_def := Vector3(0.24, 0.88, 0.41).normalized()
	var palm_r_stand := chest_pos + Vector3(-0.07, -0.34, 0.66)
	var blade_stand := Vector3(0.06, 0.24, 0.97).normalized()

	var target_palm_r_stand := palm_r_agg * agg_w + palm_r_def * def_w + palm_r_stand * stand_w
	var desired_blade_stand := (blade_agg * agg_w + blade_def * def_w + blade_stand * stand_w).normalized()

	# Running One-Handed Sprint Pose: lean forward, katana held one-handed & swept trailing behind right hip!
	var palm_r_run := chest_pos + Vector3(-0.34, -0.34 + sin(katana_walk_phase * 2.0) * 0.03, -0.28 + cos(katana_walk_phase) * 0.06)
	var blade_run := Vector3(-0.22, -0.14, -0.96).normalized()

	var eff_palm_r := target_palm_r_stand.lerp(palm_r_run, run_t)
	var eff_blade := desired_blade_stand.lerp(blade_run, run_t).normalized()

	# 1. Solve Right Arm Palm-Center 2-Bone IK
	var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
	var pole_r_stand := p_sh_r + Vector3(-0.92, -0.45, -0.18)
	var pole_r_run := p_sh_r + Vector3(-0.70, 0.25, -0.65)
	var eff_pole_r := pole_r_stand.lerp(pole_r_run, run_t)
	_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, eff_palm_r, _palm_offset_r, eff_pole_r, w)

	# 2. Orient Right Wrist so katana blade aligns along eff_blade cleanly
	if prop_idx >= 0:
		var edge_ref := Vector3.DOWN if absf(eff_blade.y) < 0.94 else Vector3.FORWARD
		_orient_weapon_hand(skel, hand_r_idx, prop_idx, KATANA_BLADE_LOCAL, KATANA_EDGE_LOCAL, eff_blade, edge_ref, w)
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, eff_palm_r, _palm_offset_r, eff_pole_r, w)

	# 3. Left Hand: Lock tightly onto lower tsuka ONLY when standing; swing freely forward-left when running!
	var sc := clampf(grip_weapon_scale, 0.75, 1.50)
	var pommel_pos: Vector3
	if prop_idx >= 0:
		var updated_prop_xf: Transform3D = skel.get_bone_global_pose(prop_idx)
		pommel_pos = updated_prop_xf * (KATANA_POMMEL_LOCAL * sc)
	else:
		var hr_xf: Transform3D = skel.get_bone_global_pose(hand_r_idx)
		pommel_pos = (hr_xf.origin + hr_xf.basis.orthonormalized() * _palm_offset_r) - eff_blade * (0.28 * sc)

	var palm_l_run := chest_pos + Vector3(0.32, -0.22 + sin(katana_walk_phase) * 0.08, 0.26 + cos(katana_walk_phase) * 0.18)
	var eff_palm_l := pommel_pos.lerp(palm_l_run, run_t)

	var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
	var pole_l_stand := p_sh_l + Vector3(0.92, -0.45, -0.18)
	var pole_l_run := p_sh_l + Vector3(0.55, -0.45, -0.55)
	var eff_pole_l := pole_l_stand.lerp(pole_l_run, run_t)
	_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, eff_palm_l, _palm_offset_l, eff_pole_l, w)

	# 4. Align Left Wrist to wrap lower tsuka proportionally to standing grip only
	if stand_factor > 0.02:
		var hl_xf: Transform3D = skel.get_bone_global_pose(hand_l_idx)
		var hr_palm: Vector3 = skel.get_bone_global_pose(prop_idx).origin if prop_idx >= 0 else skel.get_bone_global_pose(hand_r_idx).origin
		var hl_palm: Vector3 = hl_xf.origin + hl_xf.basis.orthonormalized() * _palm_offset_l
		var hilt_dir := (hr_palm - hl_palm).normalized()
		if hilt_dir.length_squared() > 0.001:
			var cur_hl_y := hl_xf.basis.orthonormalized().y.normalized()
			var q_hl := _shortest_arc_quat(cur_hl_y, hilt_dir)
			_apply_model_space_delta_rotation(skel, hand_l_idx, Quaternion.IDENTITY.slerp(q_hl, w * stand_factor * 0.45).normalized())


func _apply_polearm_ik(skel: Skeleton3D, w: float) -> void:
	# Ashigaru (yari + left-arm shield), Sohei (2H naginata), Uesugi Yamabushi (2H shakujo)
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
	var shaft_local := POLEARM_Z_LOCAL if grip_polearm_pure_z else KATANA_BLADE_LOCAL
	var sw := _get_normalized_stance_weights(katana_moving)
	var agg_w := sw.x; var def_w := sw.y; var stand_w := sw.z
	var torso_mul := 0.22 if katana_moving else 1.0

	var torso_e := {
		"spine": (Vector3(0.06, -0.14, 0.0) * agg_w + Vector3(-0.02, 0.14, 0.0) * def_w + Vector3(0.0, -0.04, 0.0) * stand_w) * torso_mul,
		"chest": (Vector3(0.04, -0.10, 0.0) * agg_w + Vector3(-0.02, 0.10, 0.0) * def_w + Vector3(0.0, -0.02, 0.0) * stand_w) * torso_mul,
		"head": (Vector3(-0.04, 0.20, 0.0) * agg_w + Vector3(0.0, -0.20, 0.0) * def_w + Vector3(0.0, 0.05, 0.0) * stand_w) * torso_mul,
	}
	_apply_euler_dict(skel, torso_e, w)

	var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
	var sway := Vector3.ZERO
	if katana_moving:
		sway = Vector3(sin(katana_walk_phase) * 0.04, absf(cos(katana_walk_phase)) * 0.04 - 0.015, cos(katana_walk_phase) * 0.03)

	var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
	var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
	var pole_r := p_sh_r + Vector3(-0.92, -0.45, -0.20)
	var pole_l := p_sh_l + Vector3(0.92, -0.45, -0.18)

	if grip_has_shield:
		# Ashigaru Yari + Left Shield: right hand grips spear cleanly forward-upward, left hand guards with shield!
		var pr_agg := chest_pos + Vector3(-0.34, -0.22, 0.56) + sway
		var pr_def := chest_pos + Vector3(-0.32, -0.08, 0.48)
		var pr_stand := chest_pos + Vector3(-0.36, -0.30, 0.42)
		var sh_agg := Vector3(0.06, 0.34, 0.94).normalized()
		var sh_def := Vector3(0.08, 0.58, 0.81).normalized()
		var sh_stand := Vector3(0.04, 0.84, 0.54).normalized()

		var tgt_r := pr_agg * agg_w + pr_def * def_w + pr_stand * stand_w
		var tgt_shaft := (sh_agg * agg_w + sh_def * def_w + sh_stand * stand_w).normalized()
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)
		if prop_idx >= 0:
			_orient_weapon_hand(skel, hand_r_idx, prop_idx, shaft_local, KATANA_EDGE_LOCAL, tgt_shaft, Vector3.DOWN, w)
			_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)

		# Shield guard in left palm clear of yari shaft
		var pl_agg := chest_pos + Vector3(0.36, -0.08, 0.52) - sway * 0.6
		var pl_def := chest_pos + Vector3(0.20, 0.06, 0.62)
		var pl_stand := chest_pos + Vector3(0.42, -0.22, 0.38)
		var tgt_l := pl_agg * agg_w + pl_def * def_w + pl_stand * stand_w
		_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, tgt_l, _palm_offset_l, pole_l, w)
	else:
		# Sohei Naginata / Uesugi Yamabushi Shakujo: 2-Handed polearm lock!
		var pr_agg := chest_pos + Vector3(-0.26, -0.24, 0.34) + sway
		var pr_def := chest_pos + Vector3(-0.24, 0.04, 0.30)
		var pr_stand := chest_pos + Vector3(-0.30, -0.32, 0.28)
		var sh_agg := Vector3(0.34, 0.44, 0.83).normalized()
		var sh_def := Vector3(0.44, 0.60, 0.67).normalized()
		var sh_stand := Vector3(0.14, 0.86, 0.49).normalized()

		var tgt_r := pr_agg * agg_w + pr_def * def_w + pr_stand * stand_w
		var tgt_shaft := (sh_agg * agg_w + sh_def * def_w + sh_stand * stand_w).normalized()
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)
		if prop_idx >= 0:
			_orient_weapon_hand(skel, hand_r_idx, prop_idx, shaft_local, KATANA_EDGE_LOCAL, tgt_shaft, Vector3.DOWN, w)
			_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)

		# Lock left palm cleanly onto forward shaft +0.46m ahead of right palm!
		var fore_grip: Vector3
		if prop_idx >= 0:
			var updated_prop_xf: Transform3D = skel.get_bone_global_pose(prop_idx)
			fore_grip = updated_prop_xf * (shaft_local * 0.46)
		else:
			fore_grip = tgt_r + tgt_shaft * 0.46
		_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, fore_grip, _palm_offset_l, pole_l, w)


func _apply_arquebus_ik(skel: Skeleton3D, w: float) -> void:
	# Teppo & Oda Tanegashima: horizontal shoulder-braced matchlock aim, left palm supporting forend +0.44m ahead!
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
	var sw := _get_normalized_stance_weights(katana_moving and not grip_aiming)
	var agg_w := sw.x; var def_w := sw.y; var stand_w := sw.z

	if grip_aiming:
		# Classic slight matchlock shooter turn so cheek aligns with stock & barrel aims straight +Z!
		_apply_euler_dict(skel, {
			"spine": Vector3(0.05, -0.18, 0.0),
			"chest": Vector3(0.03, -0.12, 0.0),
			"head": Vector3(0.04, 0.28, 0.0),
		}, w)
	elif not katana_moving:
		_apply_euler_dict(skel, {
			"spine": Vector3(0.04, -0.14, 0.0) * agg_w + Vector3(0.02, -0.10, 0.0) * def_w + Vector3(0.0, -0.05, 0.0) * stand_w,
			"chest": Vector3(0.02, -0.10, 0.0) * agg_w + Vector3(0.02, -0.08, 0.0) * def_w,
			"head": Vector3(0.02, 0.22, 0.0) * agg_w + Vector3(0.0, 0.16, 0.0) * def_w,
		}, w)

	var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
	var sway := Vector3.ZERO
	if katana_moving and not grip_aiming:
		sway = Vector3(sin(katana_walk_phase) * 0.035, absf(cos(katana_walk_phase)) * 0.035 - 0.015, 0.0)

	var target_palm_r: Vector3
	var desired_barrel: Vector3
	if grip_aiming:
		# Aiming / Firing: trigger palm tucked firmly against right shoulder-chest, barrel dead-level horizontal forward!
		target_palm_r = chest_pos + Vector3(-0.20, 0.05, 0.34)
		desired_barrel = Vector3(0.02, 0.02, 0.9996).normalized()
	elif katana_moving:
		# Marching at ready: musket braced diagonally across torso, barrel horizontal-forward!
		target_palm_r = chest_pos + Vector3(-0.24, -0.14, 0.40) + sway
		desired_barrel = Vector3(0.32, 0.16, 0.934).normalized()
	else:
		# Idle stances: Agg = level horizontal aim, Def = high braced aim, Stand = crisp low ready horizontal
		var pr_agg := chest_pos + Vector3(-0.20, 0.03, 0.36)
		var pr_def := chest_pos + Vector3(-0.18, 0.09, 0.34)
		var pr_stand := chest_pos + Vector3(-0.24, -0.12, 0.40)
		var b_agg := Vector3(0.03, 0.02, 0.999).normalized()
		var b_def := Vector3(0.02, 0.06, 0.998).normalized()
		var b_stand := Vector3(0.24, 0.18, 0.954).normalized()
		target_palm_r = pr_agg * agg_w + pr_def * def_w + pr_stand * stand_w
		desired_barrel = (b_agg * agg_w + b_def * def_w + b_stand * stand_w).normalized()

	var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
	var pole_r := p_sh_r + Vector3(-0.92, -0.35, -0.22)
	_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, target_palm_r, _palm_offset_r, pole_r, w)

	# Re-oriented Teppo_Arquebus has barrel along KATANA_BLADE_LOCAL (+Z) and top sight along Vector3.UP (+Y)
	if prop_idx >= 0:
		_orient_weapon_hand(skel, hand_r_idx, prop_idx, KATANA_BLADE_LOCAL, Vector3.UP, desired_barrel, Vector3.UP, w)
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, target_palm_r, _palm_offset_r, pole_r, w)

	# Lock Left Palm cleanly underneath forend barrel (+0.44m ahead of trigger palm along barrel axis!)
	var forend_pos: Vector3
	if prop_idx >= 0:
		var updated_prop_xf: Transform3D = skel.get_bone_global_pose(prop_idx)
		forend_pos = updated_prop_xf * (KATANA_BLADE_LOCAL * ARQUEBUS_FOREND_DIST + Vector3(0.0, -0.04, 0.0))
	else:
		forend_pos = target_palm_r + desired_barrel * ARQUEBUS_FOREND_DIST + Vector3(0.0, -0.04, 0.0)

	var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
	var pole_l := p_sh_l + Vector3(0.65, -0.82, 0.12)
	_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, forend_pos, _palm_offset_l, pole_l, w)


func _apply_dual_blade_ik(skel: Skeleton3D, w: float) -> void:
	# Shinobi & Iga Jonin: agile twin wakizashi guard, both palms centered on hilts!
	var chest_idx: int = int(pose_bones.get("chest", -1))
	var arm_r_idx: int = int(pose_bones.get("arm_R", -1))
	var fore_r_idx: int = int(pose_bones.get("forearm_R", -1))
	var hand_r_idx: int = int(pose_bones.get("hand_R", -1))
	var arm_l_idx: int = int(pose_bones.get("arm_L", -1))
	var fore_l_idx: int = int(pose_bones.get("forearm_L", -1))
	var hand_l_idx: int = int(pose_bones.get("hand_L", -1))
	if chest_idx < 0 or arm_r_idx < 0 or fore_r_idx < 0 or hand_r_idx < 0 or arm_l_idx < 0 or fore_l_idx < 0 or hand_l_idx < 0:
		return

	var prop_r_idx: int = int(pose_bones.get("prop-weapon_R", pose_bones.get("weapon_R", -1)))
	var prop_l_idx: int = int(pose_bones.get("prop-weapon_L", pose_bones.get("weapon_L", -1)))
	var sw := _get_normalized_stance_weights(katana_moving)
	var agg_w := sw.x; var def_w := sw.y; var stand_w := sw.z
	var torso_mul := 0.25 if katana_moving else 1.0

	_apply_euler_dict(skel, {
		"spine": (Vector3(0.18, -0.10, 0.0) * agg_w + Vector3(0.06, 0.14, 0.0) * def_w + Vector3(0.08, 0.0, 0.0) * stand_w) * torso_mul,
		"chest": (Vector3(0.10, -0.06, 0.0) * agg_w + Vector3(0.04, 0.10, 0.0) * def_w) * torso_mul,
		"head": (Vector3(-0.14, 0.14, 0.0) * agg_w + Vector3(-0.04, -0.20, 0.0) * def_w) * torso_mul,
	}, w)

	var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
	var sway_r := Vector3(0.0, sin(katana_walk_phase) * 0.05, cos(katana_walk_phase) * 0.07) if katana_moving else Vector3.ZERO
	var sway_l := -sway_r

	var pr_agg := chest_pos + Vector3(-0.34, -0.16, 0.56) + sway_r
	var pr_def := chest_pos + Vector3(-0.22, 0.14, 0.58)
	var pr_stand := chest_pos + Vector3(-0.38, -0.26, 0.46)
	var br_agg := Vector3(-0.16, 0.42, 0.89).normalized()
	var br_def := Vector3(0.32, 0.62, 0.72).normalized()
	var br_stand := Vector3(-0.22, 0.16, 0.96).normalized()

	var pl_agg := chest_pos + Vector3(0.34, -0.22, 0.52) + sway_l
	var pl_def := chest_pos + Vector3(0.22, 0.06, 0.58)
	var pl_stand := chest_pos + Vector3(0.38, -0.26, 0.46)
	var bl_agg := Vector3(0.22, 0.24, 0.95).normalized()
	var bl_def := Vector3(-0.32, 0.58, 0.75).normalized()
	var bl_stand := Vector3(0.22, 0.16, 0.96).normalized()

	var tgt_r := pr_agg * agg_w + pr_def * def_w + pr_stand * stand_w
	var tgt_br := (br_agg * agg_w + br_def * def_w + br_stand * stand_w).normalized()
	var tgt_l := pl_agg * agg_w + pl_def * def_w + pl_stand * stand_w
	var tgt_bl := (bl_agg * agg_w + bl_def * def_w + bl_stand * stand_w).normalized()

	var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
	var pole_r := p_sh_r + Vector3(-0.92, -0.42, -0.25)
	_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)
	if prop_r_idx >= 0:
		_orient_weapon_hand(skel, hand_r_idx, prop_r_idx, KATANA_BLADE_LOCAL, KATANA_EDGE_LOCAL, tgt_br, Vector3.DOWN, w)
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)

	var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
	var pole_l := p_sh_l + Vector3(0.92, -0.42, -0.25)
	_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, tgt_l, _palm_offset_l, pole_l, w)
	if prop_l_idx >= 0:
		_orient_weapon_hand(skel, hand_l_idx, prop_l_idx, LEFT_BLADE_LOCAL, KATANA_EDGE_LOCAL, tgt_bl, Vector3.DOWN, w)
		_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, tgt_l, _palm_offset_l, pole_l, w)


func _apply_cavalry_ik(skel: Skeleton3D, w: float) -> void:
	# Mounted Cavalry / Takeda Akazonae / Shumon Rider: right hand poised with charging curved tachi, left hand on reins!
	var chest_idx: int = int(pose_bones.get("chest", -1))
	var arm_r_idx: int = int(pose_bones.get("arm_R", -1))
	var fore_r_idx: int = int(pose_bones.get("forearm_R", -1))
	var hand_r_idx: int = int(pose_bones.get("hand_R", -1))
	var arm_l_idx: int = int(pose_bones.get("arm_L", -1))
	var fore_l_idx: int = int(pose_bones.get("forearm_L", -1))
	var hand_l_idx: int = int(pose_bones.get("hand_L", -1))
	if chest_idx < 0 or arm_r_idx < 0 or fore_r_idx < 0 or hand_r_idx < 0:
		return

	var prop_r_idx: int = int(pose_bones.get("prop-weapon_R", pose_bones.get("weapon_R", -1)))
	var sw := _get_normalized_stance_weights(katana_moving)
	var agg_w := sw.x; var def_w := sw.y; var stand_w := sw.z

	var chest_pos: Vector3 = skel.get_bone_global_pose(chest_idx).origin
	var gallop_bob := Vector3(0.0, sin(katana_walk_phase) * 0.05, cos(katana_walk_phase) * 0.03) if katana_moving else Vector3.ZERO

	var pr_agg := chest_pos + Vector3(-0.42, 0.04, 0.44) + gallop_bob
	var pr_def := chest_pos + Vector3(-0.34, 0.24, 0.38)
	var pr_stand := chest_pos + Vector3(-0.44, -0.14, 0.36)
	var b_agg := Vector3(-0.12, 0.66, 0.74).normalized()
	var b_def := Vector3(-0.06, 0.88, 0.47).normalized()
	var b_stand := Vector3(-0.14, 0.46, 0.88).normalized()

	var tgt_r := pr_agg * agg_w + pr_def * def_w + pr_stand * stand_w
	var tgt_b := (b_agg * agg_w + b_def * def_w + b_stand * stand_w).normalized()

	var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
	var pole_r := p_sh_r + Vector3(-0.92, -0.45, -0.22)
	_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)
	if prop_r_idx >= 0:
		_orient_weapon_hand(skel, hand_r_idx, prop_r_idx, KATANA_BLADE_LOCAL, KATANA_EDGE_LOCAL, tgt_b, Vector3.DOWN, w)
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, tgt_r, _palm_offset_r, pole_r, w)

	# Left palm holding reins smoothly in front-low
	if arm_l_idx >= 0 and fore_l_idx >= 0 and hand_l_idx >= 0:
		var reins_tgt := chest_pos + Vector3(0.22, -0.24, 0.52) + gallop_bob * 0.5
		var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
		var pole_l := p_sh_l + Vector3(0.85, -0.55, -0.15)
		_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, reins_tgt, _palm_offset_l, pole_l, w * 0.85)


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
		# Left bow palm extends straight out forward aiming the tall vertical Japanese Yumi bow at the enemy!
		var bow_palm_tgt := chest_pos + Vector3(0.16 + kyudo_tremble, 0.14, 1.06)
		var p_sh_l: Vector3 = skel.get_bone_global_pose(arm_l_idx).origin
		var pole_l := p_sh_l + Vector3(0.75, -0.55, 0.10)
		_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, bow_palm_tgt, _palm_offset_l, pole_l, w)

		# Right drawing palm starts near bowstring, pulls smoothly straight back to right cheek/ear, snaps back on hanare!
		var draw_start := chest_pos + Vector3(0.04, 0.14, 0.82)
		var draw_full := chest_pos + Vector3(-0.24, 0.22 + kyudo_tremble, 0.12)
		var draw_release := chest_pos + Vector3(-0.46, 0.16, -0.16)
		var right_palm_tgt := draw_start.lerp(draw_full, draw_t).lerp(draw_release, hanare)
		var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
		var pole_r := p_sh_r + Vector3(-0.95, 0.35, -0.45)
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, right_palm_tgt, _palm_offset_r, pole_r, w)
	else:
		# Idle / Marching archer: carries vertical Yumi bow cleanly in left palm at side-front, relaxed ready right palm!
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
		_solve_palm_two_bone_ik(skel, arm_l_idx, fore_l_idx, hand_l_idx, bow_carry, _palm_offset_l, p_sh_l + Vector3(0.95, -0.45, -0.25), w)

		var right_carry := chest_pos + Vector3(-0.34, -0.34, 0.32) - sway * 0.85
		var p_sh_r: Vector3 = skel.get_bone_global_pose(arm_r_idx).origin
		_solve_palm_two_bone_ik(skel, arm_r_idx, fore_r_idx, hand_r_idx, right_carry, _palm_offset_r, p_sh_r + Vector3(-0.95, -0.45, -0.25), w * (0.55 if kyudo_moving else 0.85))
