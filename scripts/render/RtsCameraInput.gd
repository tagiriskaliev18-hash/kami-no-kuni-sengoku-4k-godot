extends Node3D
class_name RtsCameraInput

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — RTS Camera, Selection & Command Controller
# Exact CameraController.ts feel: FOV 28 deg, zoom 6m-85m, pitch 0.22-1.18 rad
# (default 0.77), yaw 45 deg, exponential damping, Sobel Ink quad on Camera3D.
# Supports Marquee Selection, Double-Click same kind, Smart RMB Context Orders,
# Pure WASD/Arrows Pan, Q/E/MMB Orbit, Hero Skills [1-4], Brush [5-7], Build Rotate [Space/Tab].
# =============================================================================

signal mode_changed(mode_name: String, detail: String)
signal pause_requested()
signal toggle_hud_requested()
signal toggle_perf_requested()
signal toggle_karma_requested()

const SHADER_SOBEL := "res://shaders/sobel_ink_post.gdshader"

enum InputMode { NORMAL, ATTACK_MOVE, BUILD, BRUSH, HERO_SKILL }

var world: WorldController
var camera: Camera3D
var sobel_mat: ShaderMaterial

# Target vs Smoothed camera state
var target_focus: Vector3 = Vector3.ZERO
var focus: Vector3 = Vector3.ZERO
var target_yaw: float = 0.785398 # 45 deg
var yaw: float = 0.785398
var target_pitch: float = 0.72
var pitch: float = 0.72
var _user_pitch_offset: float = 0.0
var target_dist: float = 44.0
var dist: float = 44.0
var _pan_velocity: Vector3 = Vector3.ZERO
var _qa_focus_applied: bool = false
var _qa_move_issued: bool = false
var _qa_frames: int = 0

var _dragging_orbit: bool = false
var _marquee_active: bool = false
var _marquee_start: Vector2 = Vector2.ZERO
var _marquee_end: Vector2 = Vector2.ZERO
var _last_click_msec: int = 0
var _last_click_unit_id: int = -1

# Hero Ability 2-Stage Targeting Metadata (matches Browser InputController.ts & GameData.cs 1:1)
const HERO_SKILL_SPECS := {
	15: [ # Hero Onijutsu
		{ "type": "line", "range": 12.5, "width": 3.0, "end_radius": 0.0, "color": Color(1.0, 0.302, 0.094, 0.90), "name": "Огненный Разлом" },
		{ "type": "circle", "range": 10.0, "radius": 4.5, "color": Color(0.961, 0.651, 0.137, 0.90), "name": "Орда Терракоты" },
		{ "type": "unit", "range": 11.0, "radius": 1.35, "color": Color(1.0, 0.133, 0.220, 0.94), "name": "Пожирание" },
		{ "type": "self_aura", "range": 11.0, "radius": 11.0, "color": Color(0.902, 0.118, 0.165, 0.90), "name": "Демонический Легион" },
	],
	16: [ # Hero Dzumamoto
		{ "type": "self_aura", "range": 14.0, "radius": 14.0, "color": Color(0.345, 0.961, 0.565, 0.90), "name": "Сферы Гармонии" },
		{ "type": "self_aura", "range": 11.5, "radius": 11.5, "color": Color(1.0, 0.878, 0.322, 0.90), "name": "Солнечная Неуязвимость" },
		{ "type": "circle", "range": 15.0, "radius": 9.5, "color": Color(0.608, 0.220, 1.0, 0.90), "name": "Проклятие Затмения" },
		{ "type": "self_aura", "range": 16.0, "radius": 16.0, "color": Color(1.0, 0.682, 0.102, 0.90), "name": "Призыв Солнца" },
	],
	17: [ # Hero Shiro & Kansai Dragon
		{ "type": "self_aura", "range": 0.0, "radius": 4.0, "color": Color(0.220, 0.863, 1.0, 0.90), "name": "Небесный Взлёт" },
		{ "type": "line", "range": 17.0, "width": 2.6, "end_radius": 3.5, "color": Color(1.0, 0.322, 0.094, 0.90), "name": "Пламя Кансая" },
		{ "type": "circle", "range": 18.0, "radius": 4.4, "color": Color(1.0, 0.847, 0.282, 0.90), "name": "Град Стрел" },
		{ "type": "self_aura", "range": 0.0, "radius": 5.0, "color": Color(1.0, 0.416, 0.133, 0.90), "name": "Разъединение с Драконом" },
	],
}

# Active command mode state
var input_mode: int = InputMode.NORMAL
var pending_build_key: String = ""
var pending_build_radius: float = 2.5
var pending_build_rot: float = 0.0
var pending_brush_key: String = ""
var pending_brush_radius: float = 10.0
var pending_hero_id: int = -1
var pending_hero_slot: int = 0
var pending_skill_radius: float = 6.0
var pending_skill_spec: Dictionary = {}
var _skill_pulse_t: float = 0.0

# 3D visual helpers
var _build_ghost: MeshInstance3D
var _build_ghost_mat: StandardMaterial3D
var _target_decal: MeshInstance3D
var _target_decal_mat: StandardMaterial3D
var _hero_range_ring: MeshInstance3D
var _hero_range_ring_mat: StandardMaterial3D
var _hero_line_beam: MeshInstance3D
var _hero_line_beam_mat: StandardMaterial3D
var _order_marker: MeshInstance3D
var _order_marker_mat: StandardMaterial3D
var _order_marker_life: float = 0.0

# 2D Marquee Box Overlay
var _marquee_layer: CanvasLayer
var _marquee_rect: Panel

var _last_ground_hit: Vector3 = Vector3.ZERO
var _last_build_valid: bool = true


func setup(p_world: WorldController) -> void:
	world = p_world
	_build_camera_and_sobel()
	_build_3d_cursors()
	_build_marquee_overlay()

	var base := world.get_local_base_position()
	target_focus = Vector3(clampf(base.x, -112.0, 112.0), maxf(0.0, base.y), clampf(base.z, -112.0, 112.0))
	focus = target_focus

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		if float(gs.qa_cam_dist) > 0.0:
			target_dist = float(gs.qa_cam_dist)
			dist = target_dist
		if float(gs.qa_cam_pitch) > 0.0:
			target_pitch = float(gs.qa_cam_pitch)
			pitch = target_pitch
		else:
			target_pitch = _compute_zoom_pitch(target_dist)
			pitch = target_pitch
	_apply_camera_transform()

	world.sobel_mat = sobel_mat
	if gs != null:
		gs.apply_to_scene(get_viewport(), world.env, world.sun, sobel_mat, world.terrain_mat, world.water_mat)


func _compute_zoom_pitch(d: float) -> float:
	# Smooth cinematic pitch adaptation: low heroic angle up close, tactical overhead when zoomed out
	var zoom_t := clampf((d - 8.0) / 80.0, 0.0, 1.0)
	var base_p := lerpf(0.46, 0.86, smoothstep(0.0, 1.0, zoom_t))
	return clampf(base_p + _user_pitch_offset, 0.22, 1.18)


func _process(delta: float) -> void:
	if world == null or camera == null:
		return
	var dt := minf(delta, 0.05)
	_apply_qa_focus_if_needed()
	_handle_keyboard_pan_orbit(dt)

	# Smooth critically-damped camera glide
	var damp_pos := 1.0 - exp(-10.5 * dt)
	var damp_rot := 1.0 - exp(-11.5 * dt)
	var damp_zoom := 1.0 - exp(-9.5 * dt)
	focus = focus.lerp(target_focus, damp_pos)
	yaw = lerp_angle(yaw, target_yaw, damp_rot)
	pitch = lerpf(pitch, target_pitch, damp_rot)
	dist = lerpf(dist, target_dist, damp_zoom)
	_apply_camera_transform()

	# Update 3D build ghost / brush / hero skill target cursor
	_update_3d_cursors(dt)

	# Fade ground order ripple marker
	if _order_marker_life > 0.0:
		_order_marker_life -= dt
		if _order_marker_life <= 0.0:
			_order_marker.visible = false
		else:
			var prog := 1.0 - (_order_marker_life / 0.55)
			var sc := lerpf(0.4, 2.2, prog)
			_order_marker.scale = Vector3(sc, 1.0, sc)
			_order_marker_mat.albedo_color.a = (1.0 - prog) * 0.92


func _unhandled_input(event: InputEvent) -> void:
	if world == null or camera == null:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if _is_text_input_focused():
			return
		var ke := event as InputEventKey
		var k := ke.keycode
		if k == KEY_ESCAPE:
			if input_mode != InputMode.NORMAL:
				cancel_mode()
			else:
				pause_requested.emit()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_F1:
			toggle_hud_requested.emit()
			return
		elif k == KEY_F3:
			toggle_perf_requested.emit()
			return
		elif k == KEY_T:
			world.cycle_time_of_day()
			return
		elif k == KEY_K:
			toggle_karma_requested.emit()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_HOME:
			var base := world.get_local_base_position()
			jump_to_world(base)
			return
		elif k == KEY_1 and not ke.ctrl_pressed:
			if try_trigger_hero_skill(0):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_2 and not ke.ctrl_pressed:
			if try_trigger_hero_skill(1):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_3 and not ke.ctrl_pressed:
			if try_trigger_hero_skill(2):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_4 and not ke.ctrl_pressed:
			if try_trigger_hero_skill(3):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_5:
			start_brush_mode("bloom")
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_6:
			start_brush_mode("thunder")
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_7:
			start_brush_mode("gale")
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_8 or (k == KEY_V and not ke.ctrl_pressed and not ke.alt_pressed):
			start_brush_mode("sunrise")
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_R:
			# CRITICAL: [R] remains 100% dedicated to 45-deg wall/gate/building rotation (NEVER triggers Sunrise!)
			if input_mode == InputMode.BUILD:
				pending_build_rot = fmod(pending_build_rot + PI * 0.25, TAU)
				_play_ui_sound("ui_click")
				get_viewport().set_input_as_handled()
				return
		elif k == KEY_SPACE or k == KEY_TAB:
			if input_mode == InputMode.BUILD:
				pending_build_rot = fmod(pending_build_rot + PI * 0.25, TAU)
				get_viewport().set_input_as_handled()
				return
		elif k == KEY_F2:
			var gs := get_node_or_null("/root/GameSettings")
			if gs != null:
				gs.set_graphics_preset((int(gs.graphics_preset) + 1) % 4)
			return

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			target_dist = clampf(target_dist * 0.87, 6.0, 92.0)
			target_pitch = _compute_zoom_pitch(target_dist)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_dist = clampf(target_dist * 1.15, 6.0, 92.0)
			target_pitch = _compute_zoom_pitch(target_dist)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_left_press(mb.position, mb.shift_pressed)
			else:
				_on_left_release(mb.position, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if input_mode != InputMode.NORMAL:
				cancel_mode()
			else:
				_issue_context_right_click(mb.position)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			target_yaw -= mm.relative.x * 0.0062
			_user_pitch_offset = clampf(_user_pitch_offset + mm.relative.y * 0.0052, -0.45, 0.45)
			target_pitch = _compute_zoom_pitch(target_dist)
		elif _marquee_active:
			_marquee_end = mm.position
			_update_marquee_rect()
		else:
			_update_hover(mm.position)


# =============================================================================
# Public Command Modes & Minimap Helpers
# =============================================================================

func _clamp_focus_and_zoom() -> void:
	# Strictly clamp camera inside [-112, +112] & cap zoom-out near perimeter so raw map edge is NEVER visible!
	target_focus.x = clampf(target_focus.x, -112.0, 112.0)
	target_focus.z = clampf(target_focus.z, -112.0, 112.0)
	var edge_d := maxf(absf(target_focus.x), absf(target_focus.z))
	var edge_t := smoothstep(78.0, 112.0, edge_d)
	var max_edge_dist := lerpf(86.0, 56.0, edge_t)
	if target_dist > max_edge_dist:
		target_dist = max_edge_dist
	var min_edge_pitch := lerpf(0.24, 0.46, edge_t)
	if target_pitch < min_edge_pitch:
		target_pitch = min_edge_pitch


func jump_to_world(world_pos: Vector3) -> void:
	target_focus.x = clampf(world_pos.x, -112.0, 112.0)
	target_focus.z = clampf(world_pos.z, -112.0, 112.0)
	target_focus.y = maxf(0.0, world.sample_terrain_height(target_focus.x, target_focus.z))
	_clamp_focus_and_zoom()


func start_build_mode(bldg_key: String, footprint_radius: float) -> void:
	_notify_brush_overlay("")
	input_mode = InputMode.BUILD
	pending_build_key = bldg_key
	pending_build_radius = maxf(1.5, footprint_radius)
	pending_build_rot = 0.0
	mode_changed.emit("build", bldg_key)


func _can_cast_brush(brush_key: String) -> bool:
	if world == null:
		return true
	var key := brush_key.to_lower()
	var slot_idx := 0
	var cd_key := "bloom_cd"
	var base_cost := 40.0
	match key:
		"bloom":
			slot_idx = 0; cd_key = "bloom_cd"; base_cost = 40.0
		"thunder":
			slot_idx = 1; cd_key = "thunder_cd"; base_cost = 65.0
		"gale":
			slot_idx = 2; cd_key = "gale_cd"; base_cost = 50.0
		"sunrise":
			slot_idx = 3; cd_key = "sunrise_cd"; base_cost = 75.0
		_:
			return false

	var lp: Dictionary = world.get_local_player_dict() if world.has_method("get_local_player_dict") else {}
	var hstate: Dictionary = {}
	if lp.is_empty() and world.sim_bridge != null and world.sim_bridge.has_method("GetHudState"):
		hstate = world.sim_bridge.call("GetHudState") as Dictionary

	var cd_val := 0.0
	var cds: Variant = lp.get("brush_cooldowns", hstate.get("brush_cooldowns", []))
	if cds is Array and slot_idx < (cds as Array).size():
		cd_val = float((cds as Array)[slot_idx])
	elif lp.has(cd_key):
		cd_val = float(lp.get(cd_key, 0.0))
	elif hstate.has(cd_key):
		cd_val = float(hstate.get(cd_key, 0.0))
	if cd_val > 0.05:
		return false

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and str(gs.mode).to_lower() == "training":
		return true

	var civ_key := str(lp.get("civ", hstate.get("civ", ""))).to_lower()
	var cost_mult := 0.85 if civ_key == "uesugi" else 1.0
	var req_spirit := ceilf(base_cost * cost_mult)
	var cur_spirit := float(lp.get("spirit", hstate.get("spirit", 9999.0)))
	return cur_spirit + 0.01 >= req_spirit


func start_brush_mode(brush_key: String, force_qa: bool = false) -> void:
	if not force_qa and not _can_cast_brush(brush_key):
		_play_ui_sound("ui_click")
		return
	input_mode = InputMode.BRUSH
	pending_brush_key = brush_key
	match brush_key:
		"bloom":
			pending_brush_radius = 12.0
		"thunder":
			pending_brush_radius = 6.0
		"sunrise":
			pending_brush_radius = 16.0
		_:
			pending_brush_radius = 11.0
	_notify_brush_overlay(brush_key)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_brush_arm"):
		sm.call("play_brush_arm")
	mode_changed.emit("brush", brush_key)


func _notify_brush_overlay(power: String) -> void:
	if world == null or not world.has_method("get_brush_overlay"):
		return
	var bo: Node = world.call("get_brush_overlay")
	if bo != null and is_instance_valid(bo) and bo.has_method("set_active_power"):
		bo.call("set_active_power", power)


func _trigger_brush_stamp(power: String, screen_pos: Vector2) -> void:
	if world == null or not world.has_method("get_brush_overlay"):
		return
	var bo: Node = world.call("get_brush_overlay")
	if bo != null and is_instance_valid(bo) and bo.has_method("trigger_cast_stamp"):
		bo.call("trigger_cast_stamp", power, screen_pos)


func _get_hero_skill_spec(kind: int, slot_index: int) -> Dictionary:
	if HERO_SKILL_SPECS.has(kind):
		var arr: Array = HERO_SKILL_SPECS[kind]
		if slot_index >= 0 and slot_index < arr.size():
			return arr[slot_index] as Dictionary
	return { "type": "circle", "range": 12.0, "radius": 5.0, "color": Color(1.0, 0.78, 0.24, 0.90), "name": "Слот %d" % (slot_index + 1) }


func try_trigger_hero_skill(slot: int) -> bool:
	return _try_trigger_selected_hero_skill(slot)


func get_active_hero_skill_slot() -> int:
	return pending_hero_slot if input_mode == InputMode.HERO_SKILL else -1


func start_hero_skill(hero_id: int, slot_index: int) -> void:
	var rec := world.get_unit_record(hero_id)
	if rec.is_empty():
		return
	var kind: int = int(rec.get("kind", -1))
	var spec := _get_hero_skill_spec(kind, slot_index)
	var stype: String = str(spec.get("type", "circle"))

	# Stage 1: Instant self_aura abilities fire immediately on click / hotkey!
	if stype == "self_aura":
		var pos: Vector3 = rec.get("target_pos", Vector3.ZERO)
		_dispatch_cmd("cast_hero_skill", [hero_id, slot_index, pos.x, pos.z, -1])
		_spawn_order_marker(pos, spec.get("color", Color(1.0, 0.84, 0.34)) as Color)
		_play_ui_sound("order_ack")
		cancel_mode()
		return

	# Toggle off cleanly if pressing the exact same targeted skill slot again
	if input_mode == InputMode.HERO_SKILL and pending_hero_id == hero_id and pending_hero_slot == slot_index:
		cancel_mode()
		return

	# Stage 2: Enter live 3D ground-projection targeting mode (line / circle / unit)
	_notify_brush_overlay("")
	input_mode = InputMode.HERO_SKILL
	pending_hero_id = hero_id
	pending_hero_slot = slot_index
	pending_skill_spec = spec
	pending_skill_radius = float(spec.get("radius", 5.0))
	mode_changed.emit("hero_skill", str(spec.get("name", "Слот %d" % (slot_index + 1))))


func cancel_mode() -> void:
	if input_mode == InputMode.BRUSH or not pending_brush_key.is_empty():
		_notify_brush_overlay("")
	input_mode = InputMode.NORMAL
	pending_build_key = ""
	pending_brush_key = ""
	pending_hero_id = -1
	pending_skill_spec = {}
	if _build_ghost != null:
		_build_ghost.visible = false
	if _target_decal != null:
		_target_decal.visible = false
	if _hero_range_ring != null:
		_hero_range_ring.visible = false
	if _hero_line_beam != null:
		_hero_line_beam.visible = false
	mode_changed.emit("normal", "")


func get_frustum_ground_corners() -> PackedVector2Array:
	var out := PackedVector2Array()
	if camera == null:
		return out
	var vp_size := get_viewport().get_visible_rect().size
	var pts := [
		Vector2(0, 0),
		Vector2(vp_size.x, 0),
		Vector2(vp_size.x, vp_size.y),
		Vector2(0, vp_size.y),
	]
	for sp in pts:
		var hit := _raycast_ground(sp)
		out.append(Vector2(hit.x, hit.z))
	return out


# =============================================================================
# Selection, Context Orders & Raycasting
# =============================================================================

func _find_devour_enemy_unit(screen_pos: Vector2, ground_hit: Vector3, hero_pos: Vector3, max_range: float) -> int:
	# 1. Exact pick under cursor
	var picked := _pick_entity_at(screen_pos)
	if picked["type"] == "unit":
		var pid: int = int(picked["id"])
		if _is_valid_devour_target(pid, hero_pos, max_range):
			return pid
	# 2. Snappy 2.8m ground proximity assist so clicking near an enemy soldier locks cleanly!
	var best_id := -1
	var best_d2 := 2.8 * 2.8
	var recs := world.get_all_unit_records()
	for uid_var in recs.keys():
		var uid: int = int(uid_var)
		if not _is_valid_devour_target(uid, hero_pos, max_range):
			continue
		var rec: Dictionary = recs[uid]
		var upos: Vector3 = rec.get("target_pos", Vector3.ZERO)
		var d2 := Vector2(upos.x - ground_hit.x, upos.z - ground_hit.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best_id = uid
	return best_id


func _is_valid_devour_target(uid: int, hero_pos: Vector3, max_range: float) -> bool:
	var rec := world.get_unit_record(uid)
	if rec.is_empty():
		return false
	var team: int = int(rec.get("team", -1))
	if team == world.local_team or team == 5 or team == 7 or team == 8:
		return false
	var kind: int = int(rec.get("kind", -1))
	# Onijutsu Devour cannot swallow Altar Heroes, Daimyo, or Dragon Kansai!
	if kind == 8 or kind == 15 or kind == 16 or kind == 17 or kind == 22:
		return false
	var upos: Vector3 = rec.get("target_pos", Vector3.ZERO)
	return Vector2(upos.x - hero_pos.x, upos.z - hero_pos.z).length() <= max_range + 1.5


func _on_left_press(screen_pos: Vector2, shift: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	var queued: bool = shift or Input.is_key_pressed(KEY_SHIFT)
	match input_mode:
		InputMode.ATTACK_MOVE:
			if not world.selected_unit_ids.is_empty():
				_cmd_move(world.selected_unit_ids, hit.x, hit.z, true, queued)
				_spawn_order_marker(hit, Color(1.0, 0.28, 0.22))
				_play_ui_sound("order_ack")
			if not queued:
				cancel_mode()
			return
		InputMode.BUILD:
			var build_hit := hit
			var build_rot := pending_build_rot
			var was_snapped := false
			if queued:
				var snap_info := _compute_magnetic_build_snap(hit)
				if bool(snap_info["snapped"]):
					build_hit = snap_info["pos"] as Vector3
					build_rot = float(snap_info["rot"])
					pending_build_rot = build_rot
					was_snapped = true
			var build_ok := build_hit.y > 0.12 and absf(build_hit.x) < world.world_size * 0.46 and absf(build_hit.z) < world.world_size * 0.46
			if build_ok and not pending_build_key.is_empty():
				var builders := _get_selected_villagers()
				if not builders.is_empty():
					_cmd_build(builders, pending_build_key, build_hit.x, build_hit.z, build_rot, queued)
					_spawn_order_marker(build_hit, Color(1.0, 0.86, 0.30) if was_snapped else Color(0.32, 0.96, 0.56))
					_play_ui_sound("order_ack")
			# While Shift is held, keep BUILD ghost placement active so players can queue multiple buildings!
			if not queued:
				cancel_mode()
			return
		InputMode.BRUSH:
			var cast_power := pending_brush_key
			if not _can_cast_brush(cast_power):
				_play_ui_sound("ui_click")
				cancel_mode()
				return
			_cmd_cast_brush(cast_power, hit.x, hit.z)
			_trigger_brush_stamp(cast_power, screen_pos)
			var marker_col := Color(1.0, 0.72, 0.88)
			if cast_power == "thunder":
				marker_col = Color(0.62, 0.90, 1.0)
			elif cast_power == "gale":
				marker_col = Color(0.32, 0.96, 0.82)
			elif cast_power == "sunrise":
				marker_col = Color(1.0, 0.74, 0.22)
			_spawn_order_marker(hit, marker_col)
			cancel_mode()
			return
		InputMode.HERO_SKILL:
			var hrec := world.get_unit_record(pending_hero_id)
			if hrec.is_empty():
				cancel_mode()
				return
			var hpos: Vector3 = hrec.get("target_pos", hit)
			var stype: String = str(pending_skill_spec.get("type", "circle"))
			var cast_range: float = float(pending_skill_spec.get("range", 12.0))
			var scol: Color = pending_skill_spec.get("color", Color(1.0, 0.78, 0.24)) as Color
			var tx: float = hit.x
			var tz: float = hit.z
			var target_uid: int = -1

			if stype == "unit":
				target_uid = _find_devour_enemy_unit(screen_pos, hit, hpos, cast_range)
				if target_uid < 0:
					_play_ui_sound("ui_click")
					return # Keep targeting active until a valid enemy unit is clicked (RMB/Esc cancels)
				var trec := world.get_unit_record(target_uid)
				var tpos: Vector3 = trec.get("target_pos", hit)
				tx = tpos.x
				tz = tpos.z
			else:
				var delta_xz := Vector2(hit.x - hpos.x, hit.z - hpos.z)
				if cast_range > 0.1 and delta_xz.length() > cast_range:
					var clamped := delta_xz.normalized() * cast_range
					tx = hpos.x + clamped.x
					tz = hpos.z + clamped.y

			_dispatch_cmd("cast_hero_skill", [pending_hero_id, pending_hero_slot, tx, tz, target_uid])
			_spawn_order_marker(Vector3(tx, world.sample_terrain_height(tx, tz), tz), scol)
			_play_ui_sound("order_ack")
			cancel_mode()
			return

	_marquee_active = true
	_marquee_start = screen_pos
	_marquee_end = screen_pos
	_update_marquee_rect()


func _on_left_release(screen_pos: Vector2, shift: bool) -> void:
	if not _marquee_active:
		return
	_marquee_active = false
	_marquee_rect.visible = false

	var drag_dist := _marquee_start.distance_to(screen_pos)
	if drag_dist > 8.0:
		_select_units_in_marquee(Rect2(_marquee_start, Vector2.ZERO).expand(screen_pos), shift)
		return

	# Single click selection
	var picked := _pick_entity_at(screen_pos)
	var now := Time.get_ticks_msec()
	if picked["type"] == "unit":
		var uid: int = int(picked["id"])
		var rec := world.get_unit_record(uid)
		var is_dbl := (uid == _last_click_unit_id and (now - _last_click_msec) < 380)
		_last_click_unit_id = uid
		_last_click_msec = now

		if is_dbl and int(rec.get("team", -1)) == world.local_team:
			_select_all_on_screen_same_kind(int(rec.get("kind", -1)))
		elif shift:
			var arr := PackedInt32Array(world.selected_unit_ids)
			var idx := arr.find(uid)
			if idx >= 0:
				arr.remove_at(idx)
			else:
				arr.append(uid)
			world.set_selection(arr, -1)
		else:
			world.set_selection(PackedInt32Array([uid]), -1)
		_play_ui_sound("ui_click")
	elif picked["type"] == "building":
		world.set_selection(PackedInt32Array(), int(picked["id"]))
		_play_ui_sound("ui_click")
	else:
		if not shift:
			world.set_selection(PackedInt32Array(), -1)


func _select_units_in_marquee(rect: Rect2, shift: bool) -> void:
	var result := PackedInt32Array(world.selected_unit_ids) if shift else PackedInt32Array()
	var recs := world.get_all_unit_records()
	for uid in recs.keys():
		var rec: Dictionary = recs[uid]
		if int(rec.get("team", -1)) != world.local_team:
			continue
		var node: Node3D = rec["node"]
		if node == null or not node.visible or camera.is_position_behind(node.position):
			continue
		var sp := camera.unproject_position(node.position + Vector3(0, 0.9, 0))
		if rect.has_point(sp):
			if not result.has(uid):
				result.append(uid)
	world.set_selection(result, -1)
	if not result.is_empty():
		_play_ui_sound("ui_click")


func _select_all_on_screen_same_kind(unit_kind: int) -> void:
	var vp_rect := get_viewport().get_visible_rect()
	var result := PackedInt32Array()
	var recs := world.get_all_unit_records()
	for uid in recs.keys():
		var rec: Dictionary = recs[uid]
		if int(rec.get("team", -1)) != world.local_team or int(rec.get("kind", -1)) != unit_kind:
			continue
		var node: Node3D = rec["node"]
		if node == null or not node.visible or camera.is_position_behind(node.position):
			continue
		var sp := camera.unproject_position(node.position + Vector3(0, 0.9, 0))
		if vp_rect.has_point(sp):
			result.append(uid)
	world.set_selection(result, -1)


func _issue_context_right_click(screen_pos: Vector2) -> void:
	if world.selected_unit_ids.is_empty():
		return

	var queued: bool = Input.is_key_pressed(KEY_SHIFT)
	var picked := _pick_entity_at(screen_pos)
	var hit := _raycast_ground(screen_pos)
	var villagers := _get_selected_villagers()

	if picked["type"] == "unit":
		var tid: int = int(picked["id"])
		var rec := world.get_unit_record(tid)
		if int(rec.get("team", -1)) != world.local_team:
			_cmd_attack_unit(world.selected_unit_ids, tid, queued)
			_spawn_order_marker(rec.get("target_pos", hit), Color(1.0, 0.24, 0.18))
			_play_ui_sound("order_ack")
			return

	elif picked["type"] == "building":
		var bid: int = int(picked["id"])
		var rec := world.get_building_record(bid)
		var bpos: Vector3 = rec.get("pos", hit)
		if int(rec.get("team", -1)) != world.local_team:
			_cmd_attack_building(world.selected_unit_ids, bid, queued)
			_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
			_play_ui_sound("order_ack")
			return
		else:
			var kind: int = int(rec.get("kind", -1))
			var hp: float = float(rec.get("hp", 1.0))
			var max_hp: float = float(rec.get("max_hp", 1.0))
			var constructed := (int(rec.get("flags", 0)) & 1) != 0
			if not villagers.is_empty() and (not constructed or hp < max_hp * 0.99):
				_cmd_repair(villagers, bid, queued)
				_spawn_order_marker(bpos, Color(0.35, 0.95, 0.55))
				_play_ui_sound("order_ack")
				return
			elif kind == 5 and not villagers.is_empty(): # Rice Farm
				_cmd_gather_farm(villagers, bid, queued)
				_spawn_order_marker(bpos, Color(0.95, 0.85, 0.32))
				_play_ui_sound("order_ack")
				return
			else:
				_cmd_garrison(world.selected_unit_ids, bid)
				_spawn_order_marker(bpos, Color(0.45, 0.85, 1.0))
				_play_ui_sound("order_ack")
				return

	elif picked["type"] == "animal":
		_cmd_hunt_animal(world.selected_unit_ids, int(picked["id"]), queued)
		_spawn_order_marker(hit, Color(1.0, 0.56, 0.20))
		_play_ui_sound("order_ack")
		return

	# Check nearby resource node for villager gathering
	if not villagers.is_empty():
		var res_id := world.find_nearest_resource_id(hit, 3.8)
		if res_id >= 0:
			_cmd_gather(villagers, res_id, queued)
			_spawn_order_marker(hit, Color(0.42, 0.95, 0.56))
			_play_ui_sound("order_ack")
			return

	# Default ground move
	_cmd_move(world.selected_unit_ids, hit.x, hit.z, false, queued)
	_spawn_order_marker(hit, Color(1.0, 0.88, 0.38))
	_play_ui_sound("order_ack")


func _pick_entity_at(screen_pos: Vector2) -> Dictionary:
	# 1. Layer-2 PickCollider physics raycast
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 260.0, 2)
		query.collide_with_areas = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit.has("collider"):
			var col: Object = hit["collider"]
			if col != null and col.has_meta("entity_type"):
				return { "type": str(col.get_meta("entity_type")), "id": int(col.get_meta("entity_id")) }

	# 2. Screen-space proximity fallback (guarantees snappy picking even at 85m RTS zoom)
	var best_type := ""
	var best_id := -1
	var best_d2 := 26.0 * 26.0
	for uid in world.get_all_unit_records().keys():
		var rec: Dictionary = world.get_unit_record(uid)
		var node: Node3D = rec["node"]
		if node == null or not node.visible or camera.is_position_behind(node.position):
			continue
		var sp := camera.unproject_position(node.position + Vector3(0, 1.0, 0))
		var d2 := sp.distance_squared_to(screen_pos)
		if d2 < best_d2:
			best_d2 = d2; best_type = "unit"; best_id = uid

	if best_id < 0:
		best_d2 = 42.0 * 42.0
		for bid in world.get_all_building_records().keys():
			var rec: Dictionary = world.get_building_record(bid)
			var bpos: Vector3 = rec["pos"]
			if camera.is_position_behind(bpos):
				continue
			var sp := camera.unproject_position(bpos + Vector3(0, 1.8, 0))
			var d2 := sp.distance_squared_to(screen_pos)
			if d2 < best_d2:
				best_d2 = d2; best_type = "building"; best_id = bid

	return { "type": best_type, "id": best_id }


func _update_hover(screen_pos: Vector2) -> void:
	var picked := _pick_entity_at(screen_pos)
	world.hovered_entity_type = str(picked["type"])
	world.hovered_entity_id = int(picked["id"])


func _raycast_ground(screen_pos: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return focus
	var t := -origin.y / dir.y
	t = clampf(t, 0.5, 420.0)
	var p := origin + dir * t
	# Refine once against actual terrain height
	var h := world.sample_terrain_height(p.x, p.z)
	if absf(dir.y) > 0.01:
		var t2 := (h - origin.y) / dir.y
		if t2 > 0.5 and t2 < 420.0:
			p = origin + dir * t2
			p.y = world.sample_terrain_height(p.x, p.z)
	var lim := world.world_size * 0.49
	p.x = clampf(p.x, -lim, lim)
	p.z = clampf(p.z, -lim, lim)
	return p


# =============================================================================
# Keyboard Movement, Camera Transform & 3D Cursors
# =============================================================================

func _apply_qa_focus_if_needed() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	var tgt: String = str(gs.qa_focus_target)
	if tgt.is_empty():
		return
	_qa_frames += 1
	if not _qa_focus_applied and _qa_frames >= 4:
		var found := Vector3.ZERO
		var ok := false
		if tgt == "kitsune":
			var kp := world.find_animal_position_by_kind(12)
			if kp != Vector3(99999.0, 0.0, 0.0):
				found = kp + Vector3(0.0, 0.85, 0.0)
				ok = true
		elif tgt == "wolf":
			var wp := world.find_animal_position_by_kind(9)
			if wp != Vector3(99999.0, 0.0, 0.0):
				found = wp + Vector3(0.0, 0.75, 0.0)
				ok = true
		elif tgt == "units":
			var up := world.find_local_unit_cluster_center()
			if up != Vector3(99999.0, 0.0, 0.0):
				found = up + Vector3(0.0, 0.7, 0.0)
				ok = true
		elif tgt == "river":
			if world.sim_bridge != null and world.sim_bridge.has_method("GetFords"):
				var fords: Array = world.sim_bridge.GetFords()
				if not fords.is_empty():
					var f0: Dictionary = fords[0]
					found = Vector3(float(f0.get("x", 0.0)), maxf(0.0, float(f0.get("y", 0.0))), float(f0.get("z", 0.0)))
					ok = true
			if not ok:
				found = Vector3(0.0, 0.0, 0.0)
				ok = true
		elif tgt == "sacred":
			if world.has_method("get_first_sacred_site_position"):
				var sp: Vector3 = world.call("get_first_sacred_site_position")
				if sp != Vector3(99999.0, 0.0, 0.0):
					found = sp
					ok = true
			if not ok:
				found = Vector3(0.0, maxf(0.0, world.sample_terrain_height(0.0, 0.0)), 0.0)
				ok = true
		elif tgt == "hamlet":
			# Prefer a neutral hamlet Minka house or rice paddy close to the center/river
			var best_d2 := 1e12
			for rec_v in world.get_all_building_records().values():
				var rec: Dictionary = rec_v
				var bk: int = int(rec.get("kind", -1))
				if bk == 1 or bk == 5 or int(rec.get("team", -1)) == 5:
					var bp: Vector3 = rec.get("pos", Vector3.ZERO)
					var d2 := bp.x * bp.x + bp.z * bp.z
					if d2 < best_d2:
						best_d2 = d2
						found = Vector3(bp.x, maxf(0.0, bp.y), bp.z)
						ok = true
		if ok:
			target_focus = found
			focus = found
			if float(gs.qa_cam_dist) > 0.0:
				target_dist = float(gs.qa_cam_dist)
				dist = target_dist
			if float(gs.qa_cam_pitch) > 0.0:
				target_pitch = float(gs.qa_cam_pitch)
				pitch = target_pitch
			_qa_focus_applied = true
	if tgt == "units" and not _qa_move_issued and _qa_frames == 12:
		_qa_move_issued = true
		var my_units := PackedInt32Array()
		var center := Vector3.ZERO
		for uid in world.get_all_unit_records().keys():
			var rec: Dictionary = world.get_unit_record(uid)
			if int(rec.get("team", -1)) == world.local_team:
				my_units.append(int(uid))
				center += rec.get("target_pos", Vector3.ZERO) as Vector3
		if not my_units.is_empty():
			world.set_selection(my_units, -1)
			if world.sim_bridge != null:
				center /= float(my_units.size())
				world.sim_bridge.CmdMove(my_units, center.x + 14.0, center.z + 12.0, true)


func _handle_keyboard_pan_orbit(delta: float) -> void:
	var typing := _is_text_input_focused()
	var move := Vector2.ZERO
	if not typing:
		if Input.is_action_pressed("cam_forward") or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move.y += 1.0
		if Input.is_action_pressed("cam_back") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move.y -= 1.0
		if Input.is_action_pressed("cam_left") or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move.x -= 1.0
		if Input.is_action_pressed("cam_right") or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move.x += 1.0

	var desired_vel := Vector3.ZERO
	if move.length_squared() > 0.001:
		move = move.normalized()
		var pan_speed := clampf(dist * 1.12, 14.0, 68.0)
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		desired_vel = (right * move.x + fwd * move.y) * pan_speed

	# Smooth inertial acceleration / coasting stop (no jarring snaps)
	var vel_damp := 1.0 - exp(-11.0 * delta)
	_pan_velocity = _pan_velocity.lerp(desired_vel, vel_damp)
	if _pan_velocity.length_squared() > 0.0004:
		target_focus += _pan_velocity * delta
		target_focus.x = clampf(target_focus.x, -112.0, 112.0)
		target_focus.z = clampf(target_focus.z, -112.0, 112.0)
		target_focus.y = maxf(0.0, world.sample_terrain_height(target_focus.x, target_focus.z))
	_clamp_focus_and_zoom()

	if not typing:
		if Input.is_key_pressed(KEY_Q):
			target_yaw += 1.35 * delta
		if Input.is_key_pressed(KEY_E):
			target_yaw -= 1.35 * delta


func _apply_camera_transform() -> void:
	if camera == null:
		return
	var horiz := cos(pitch) * dist
	var vert := sin(pitch) * dist
	var offset := Vector3(sin(yaw) * horiz, vert, cos(yaw) * horiz)
	camera.position = focus + offset
	camera.look_at(focus, Vector3.UP)


func _build_camera_and_sobel() -> void:
	camera = Camera3D.new()
	camera.name = "RtsCamera4K"
	camera.fov = 28.0
	camera.near = 0.5
	camera.far = 760.0
	camera.current = true
	add_child(camera)

	var sobel_shader := load(SHADER_SOBEL) as Shader
	if sobel_shader != null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		quad.flip_faces = true
		sobel_mat = ShaderMaterial.new()
		sobel_mat.shader = sobel_shader
		sobel_mat.set_shader_parameter("enable_ink_pass", true)
		sobel_mat.set_shader_parameter("outline_thickness", 1.90)
		sobel_mat.set_shader_parameter("fade_start", 88.0)
		sobel_mat.set_shader_parameter("fade_end", 175.0)

		var qmi := MeshInstance3D.new()
		qmi.name = "SobelInkPostQuad"
		qmi.mesh = quad
		qmi.material_override = sobel_mat
		qmi.extra_cull_margin = 16384.0
		qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		camera.add_child(qmi)


func _make_targeting_circle_tex(res: int, dashed: bool) -> ImageTexture:
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for py in range(res):
		var dy := (float(py) + 0.5 - half) / half
		for px in range(res):
			var dx := (float(px) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r > 0.99:
				continue
			var ang := fposmod(atan2(dy, dx) + TAU, TAU)
			var ring_r := 0.92 if dashed else 0.88
			var w := 0.032 if dashed else 0.055
			var dr := absf(r - ring_r)
			var edge := 1.0 - smoothstep(w * 0.5, w * 1.25, dr)
			var fill := (0.04 if dashed else 0.16) * (1.0 - smoothstep(ring_r - 0.03, ring_r + 0.02, r))
			var dash_m := 1.0
			if dashed:
				dash_m = smoothstep(0.15, 0.35, 0.5 + 0.5 * sin(ang * 24.0))
			var a := clampf(edge * dash_m + fill, 0.0, 1.0)
			if a > 0.004:
				img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_targeting_beam_tex(w_px: int, h_px: int) -> ImageTexture:
	var img := Image.create(w_px, h_px, false, Image.FORMAT_RGBA8)
	for py in range(h_px):
		var v := (float(py) + 0.5) / float(h_px) # 0 = hero base, 1 = beam tip
		var along_fade := smoothstep(0.0, 0.06, v) * (1.0 - smoothstep(0.92, 1.0, v))
		for px in range(w_px):
			var u := (float(px) + 0.5) / float(w_px) * 2.0 - 1.0 # -1..+1 across beam width
			var abs_u := absf(u)
			var border := 1.0 - smoothstep(0.76, 0.96, abs_u)
			var side_rim := exp(-pow((abs_u - 0.84) / 0.10, 2.0)) * 0.92
			var center_spine := exp(-pow(abs_u / 0.16, 2.0)) * 0.45
			var body_fill := 0.24 * border
			# Forward chevron arrowheads along the beam
			var chev_v := fposmod(v * 5.0 - abs_u * 0.65, 1.0)
			var chev := exp(-pow((chev_v - 0.5) / 0.12, 2.0)) * 0.40 * border
			var a := clampf((body_fill + side_rim + center_spine + chev) * along_fade, 0.0, 1.0)
			if a > 0.004:
				img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_3d_cursors() -> void:
	_build_ghost = MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.0, 2.4, 1.0)
	_build_ghost.mesh = bmesh
	_build_ghost_mat = StandardMaterial3D.new()
	_build_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_build_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_build_ghost_mat.albedo_color = Color(0.24, 0.96, 0.48, 0.45)
	_build_ghost.material_override = _build_ghost_mat
	_build_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_ghost.visible = false
	add_child(_build_ghost)

	var aoe_tex := _make_targeting_circle_tex(128, false)
	var range_tex := _make_targeting_circle_tex(128, true)
	var beam_tex := _make_targeting_beam_tex(64, 128)

	var aoe_plane := PlaneMesh.new()
	aoe_plane.size = Vector2(2.0, 2.0)
	_target_decal = MeshInstance3D.new()
	_target_decal.mesh = aoe_plane
	_target_decal_mat = StandardMaterial3D.new()
	_target_decal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_target_decal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_target_decal_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_target_decal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_target_decal_mat.albedo_texture = aoe_tex
	_target_decal_mat.albedo_color = Color(1.0, 0.72, 0.85, 0.88)
	_target_decal_mat.render_priority = 5
	_target_decal.material_override = _target_decal_mat
	_target_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_decal.visible = false
	add_child(_target_decal)

	var range_plane := PlaneMesh.new()
	range_plane.size = Vector2(2.0, 2.0)
	_hero_range_ring = MeshInstance3D.new()
	_hero_range_ring.name = "HeroSkillRangeRing"
	_hero_range_ring.mesh = range_plane
	_hero_range_ring_mat = StandardMaterial3D.new()
	_hero_range_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hero_range_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hero_range_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_hero_range_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hero_range_ring_mat.albedo_texture = range_tex
	_hero_range_ring_mat.albedo_color = Color(1.0, 0.86, 0.42, 0.65)
	_hero_range_ring_mat.render_priority = 4
	_hero_range_ring.material_override = _hero_range_ring_mat
	_hero_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero_range_ring.visible = false
	add_child(_hero_range_ring)

	var beam_plane := PlaneMesh.new()
	beam_plane.size = Vector2(1.0, 1.0)
	_hero_line_beam = MeshInstance3D.new()
	_hero_line_beam.name = "HeroSkillLineBeam"
	_hero_line_beam.mesh = beam_plane
	_hero_line_beam_mat = StandardMaterial3D.new()
	_hero_line_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hero_line_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hero_line_beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_hero_line_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hero_line_beam_mat.albedo_texture = beam_tex
	_hero_line_beam_mat.albedo_color = Color(1.0, 0.34, 0.10, 0.90)
	_hero_line_beam_mat.render_priority = 6
	_hero_line_beam.material_override = _hero_line_beam_mat
	_hero_line_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero_line_beam.visible = false
	add_child(_hero_line_beam)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.90
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 8
	_order_marker = MeshInstance3D.new()
	_order_marker.mesh = ring
	_order_marker_mat = StandardMaterial3D.new()
	_order_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_order_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_order_marker_mat.albedo_color = Color(1.0, 0.88, 0.36, 0.9)
	_order_marker_mat.emission_enabled = true
	_order_marker_mat.emission = Color(1.0, 0.88, 0.36)
	_order_marker_mat.emission_energy_multiplier = 2.8
	_order_marker.material_override = _order_marker_mat
	_order_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_order_marker.visible = false
	add_child(_order_marker)


func _update_3d_cursors(delta: float) -> void:
	_skill_pulse_t += delta
	var mp := get_viewport().get_mouse_position()
	_last_ground_hit = _raycast_ground(mp)

	if input_mode == InputMode.BUILD:
		_build_ghost.visible = true
		_target_decal.visible = false
		_hero_range_ring.visible = false
		_hero_line_beam.visible = false
		var ghost_pos := _last_ground_hit
		var snapped := false
		if Input.is_key_pressed(KEY_SHIFT):
			var snap_info := _compute_magnetic_build_snap(_last_ground_hit)
			if bool(snap_info["snapped"]):
				ghost_pos = snap_info["pos"] as Vector3
				pending_build_rot = float(snap_info["rot"])
				snapped = true
		_build_ghost.position = ghost_pos + Vector3(0, 1.2, 0)
		_build_ghost.rotation.y = pending_build_rot
		var d := pending_build_radius * 1.7
		_build_ghost.scale = Vector3(d, 1.0, d)
		_last_build_valid = ghost_pos.y > 0.12 and absf(ghost_pos.x) < world.world_size * 0.46 and absf(ghost_pos.z) < world.world_size * 0.46
		if not _last_build_valid:
			_build_ghost_mat.albedo_color = Color(0.98, 0.22, 0.18, 0.52)
		elif snapped:
			# Tactile bright burnished gold glow when magnetically snapped flush to a neighboring building!
			_build_ghost_mat.albedo_color = Color(1.0, 0.84, 0.24, 0.60)
		else:
			_build_ghost_mat.albedo_color = Color(0.24, 0.96, 0.48, 0.45)
	elif input_mode == InputMode.BRUSH:
		_build_ghost.visible = false
		_hero_range_ring.visible = false
		_hero_line_beam.visible = false
		_target_decal.visible = true
		var rad := pending_brush_radius
		_target_decal.position = _last_ground_hit + Vector3(0, 0.22, 0)
		_target_decal.scale = Vector3(rad, 1.0, rad)
		_target_decal.rotation.y = _skill_pulse_t * 0.45
		var col := Color(1.0, 0.62, 0.80, 0.88)
		if pending_brush_key == "thunder":
			col = Color(0.65, 0.88, 1.0, 0.90)
		elif pending_brush_key == "gale":
			col = Color(0.32, 0.92, 0.82, 0.90)
		elif pending_brush_key == "sunrise":
			col = Color(1.0, 0.722, 0.220, 0.94)
		_target_decal_mat.albedo_color = col
	elif input_mode == InputMode.HERO_SKILL:
		_build_ghost.visible = false
		var hrec := world.get_unit_record(pending_hero_id)
		if hrec.is_empty():
			cancel_mode()
			return
		var hnode: Node3D = hrec.get("node", null)
		var hpos: Vector3 = hnode.position if (hnode != null and is_instance_valid(hnode)) else (hrec.get("target_pos", Vector3.ZERO) as Vector3)
		var hground_y := maxf(0.0, world.sample_terrain_height(hpos.x, hpos.z))
		var stype: String = str(pending_skill_spec.get("type", "circle"))
		var cast_range: float = float(pending_skill_spec.get("range", 12.0))
		var scol: Color = pending_skill_spec.get("color", Color(1.0, 0.78, 0.24, 0.90)) as Color
		var pulse := 0.94 + 0.06 * sin(_skill_pulse_t * 6.0)

		# Always show translucent outer range ring around hero!
		if cast_range > 0.5:
			_hero_range_ring.visible = true
			_hero_range_ring.position = Vector3(hpos.x, hground_y + 0.16, hpos.z)
			_hero_range_ring.scale = Vector3(cast_range, 1.0, cast_range)
			_hero_range_ring.rotation.y = _skill_pulse_t * 0.22
			_hero_range_ring_mat.albedo_color = Color(scol.r, scol.g, scol.b, 0.52)
		else:
			_hero_range_ring.visible = false

		if stype == "line":
			var dir2 := Vector2(_last_ground_hit.x - hpos.x, _last_ground_hit.z - hpos.z)
			if dir2.length_squared() < 0.01:
				dir2 = Vector2(sin(hnode.rotation.y), cos(hnode.rotation.y)) if hnode != null else Vector2(0.0, 1.0)
			else:
				dir2 = dir2.normalized()
			var beam_len := cast_range
			var beam_w: float = float(pending_skill_spec.get("width", 2.8))
			var mid_x := hpos.x + dir2.x * (beam_len * 0.5)
			var mid_z := hpos.z + dir2.y * (beam_len * 0.5)
			var mid_y := maxf(hground_y, world.sample_terrain_height(mid_x, mid_z)) + 0.24
			_hero_line_beam.visible = true
			_hero_line_beam.position = Vector3(mid_x, mid_y, mid_z)
			_hero_line_beam.rotation = Vector3(0.0, atan2(dir2.x, dir2.y), 0.0)
			_hero_line_beam.scale = Vector3(beam_w * pulse, 1.0, beam_len)
			_hero_line_beam_mat.albedo_color = Color(scol.r, scol.g, scol.b, 0.88)

			# End-of-line explosion circle (e.g. Shiro Dragon Fireball 3.5m blast at 17m tip!)
			var end_rad: float = float(pending_skill_spec.get("end_radius", 0.0))
			if end_rad > 0.2:
				var tip_x := hpos.x + dir2.x * beam_len
				var tip_z := hpos.z + dir2.y * beam_len
				var tip_y := maxf(0.0, world.sample_terrain_height(tip_x, tip_z)) + 0.25
				_target_decal.visible = true
				_target_decal.position = Vector3(tip_x, tip_y, tip_z)
				_target_decal.scale = Vector3(end_rad * pulse, 1.0, end_rad * pulse)
				_target_decal.rotation.y = -_skill_pulse_t * 0.85
				_target_decal_mat.albedo_color = Color(scol.r, scol.g, scol.b, 0.92)
			else:
				_target_decal.visible = false
		elif stype == "circle":
			_hero_line_beam.visible = false
			var aim2 := Vector2(_last_ground_hit.x - hpos.x, _last_ground_hit.z - hpos.z)
			if cast_range > 0.1 and aim2.length() > cast_range:
				aim2 = aim2.normalized() * cast_range
			var cx := hpos.x + aim2.x
			var cz := hpos.z + aim2.y
			var cy := maxf(0.0, world.sample_terrain_height(cx, cz)) + 0.24
			var aoe_r: float = float(pending_skill_spec.get("radius", 4.5))
			_target_decal.visible = true
			_target_decal.position = Vector3(cx, cy, cz)
			_target_decal.scale = Vector3(aoe_r * pulse, 1.0, aoe_r * pulse)
			_target_decal.rotation.y = _skill_pulse_t * 0.65
			_target_decal_mat.albedo_color = Color(scol.r, scol.g, scol.b, 0.90)
		elif stype == "unit":
			_hero_line_beam.visible = false
			var tid := _find_devour_enemy_unit(mp, _last_ground_hit, hpos, cast_range)
			if tid >= 0:
				var trec := world.get_unit_record(tid)
				var tpos: Vector3 = trec.get("target_pos", _last_ground_hit)
				var tnode: Node3D = trec.get("node", null)
				if tnode != null and is_instance_valid(tnode):
					tpos = tnode.position
				var trad := maxf(1.25, float(trec.get("radius", 0.7)) * 1.95) * pulse
				_target_decal.visible = true
				_target_decal.position = Vector3(tpos.x, maxf(0.0, world.sample_terrain_height(tpos.x, tpos.z)) + 0.24, tpos.z)
				_target_decal.scale = Vector3(trad, 1.0, trad)
				_target_decal.rotation.y = _skill_pulse_t * 1.6
				_target_decal_mat.albedo_color = Color(1.0, 0.16, 0.22, 0.96)
			else:
				_target_decal.visible = true
				_target_decal.position = _last_ground_hit + Vector3(0.0, 0.22, 0.0)
				_target_decal.scale = Vector3(1.1, 1.0, 1.1)
				_target_decal.rotation.y = 0.0
				_target_decal_mat.albedo_color = Color(scol.r, scol.g, scol.b, 0.42)
	else:
		_build_ghost.visible = false
		_target_decal.visible = false
		_hero_range_ring.visible = false
		_hero_line_beam.visible = false


func _spawn_order_marker(pos: Vector3, col: Color) -> void:
	_order_marker.position = pos + Vector3(0, 0.18, 0)
	_order_marker.scale = Vector3(0.4, 1.0, 0.4)
	_order_marker_mat.albedo_color = col
	_order_marker_mat.emission = col
	_order_marker.visible = true
	_order_marker_life = 0.55


func _build_marquee_overlay() -> void:
	_marquee_layer = CanvasLayer.new()
	_marquee_layer.layer = 5
	add_child(_marquee_layer)

	_marquee_rect = Panel.new()
	_marquee_rect.visible = false
	_marquee_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.86, 0.36, 0.14)
	style.border_color = Color(1.0, 0.88, 0.42, 0.92)
	style.set_border_width_all(2)
	_marquee_rect.add_theme_stylebox_override("panel", style)
	_marquee_layer.add_child(_marquee_rect)


func _update_marquee_rect() -> void:
	var r := Rect2(_marquee_start, Vector2.ZERO).expand(_marquee_end)
	_marquee_rect.position = r.position
	_marquee_rect.size = r.size
	_marquee_rect.visible = r.size.length() > 6.0


func _get_selected_villagers() -> PackedInt32Array:
	var out := PackedInt32Array()
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		if int(rec.get("kind", -1)) == 0 and int(rec.get("team", -1)) == world.local_team:
			out.append(uid)
	return out


func _has_selected_hero() -> bool:
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var k: int = int(rec.get("kind", -1))
		if k == 15 or k == 16 or k == 17:
			return true
	return false


func _try_trigger_selected_hero_skill(slot: int) -> bool:
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var k: int = int(rec.get("kind", -1))
		if (k == 15 or k == 16 or k == 17) and int(rec.get("team", -1)) == world.local_team:
			start_hero_skill(uid, slot)
			return true
	return false


func _play_ui_sound(cue: String) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play(cue, -5.0, 0.04, 60)


# =============================================================================
# Authoritative Multiplayer Command Routing & Chat-Focus Guard
# =============================================================================

func _is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus_ctrl := vp.gui_get_focus_owner()
	return focus_ctrl is LineEdit or focus_ctrl is TextEdit


func _is_net_client() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_net_client") and nm.is_net_client()


func _send_net_cmd(cmd_name: String, args: Array) -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	if nm.has_method("send_game_cmd"):
		nm.call("send_game_cmd", cmd_name, args)
	elif nm.has_method("send_cmd"):
		nm.call("send_cmd", cmd_name, args)


var _sim_method_arg_counts: Dictionary = {}


func _compute_magnetic_build_snap(raw_hit: Vector3) -> Dictionary:
	var result := { "pos": raw_hit, "rot": pending_build_rot, "snapped": false }
	if world == null:
		return result
	var bldgs: Array = world.get_all_building_records().values()
	if bldgs.is_empty():
		return result

	var low_key := pending_build_key.to_lower()
	var is_wall_or_gate := low_key.contains("wall") or low_key.contains("gate")
	var margin := 0.08 if is_wall_or_gate else 0.42
	var hit_xz := Vector2(raw_hit.x, raw_hit.z)

	var best_cand_d2 := 1e12
	var best_xz := hit_xz
	var best_rot := pending_build_rot
	var found_snap := false

	for rec_v in bldgs:
		var rec: Dictionary = rec_v
		var bpos: Vector3 = rec.get("pos", Vector3.ZERO)
		var brad: float = maxf(1.2, float(rec.get("radius", 2.5)))
		var brot: float = float(rec.get("rot", 0.0))
		var b_xz := Vector2(bpos.x, bpos.z)
		var max_pull := brad + pending_build_radius + 3.0
		if hit_xz.distance_to(b_xz) > max_pull:
			continue

		var snap_dist := brad + pending_build_radius + margin
		var fwd := Vector2(sin(brot), cos(brot))
		var right := Vector2(cos(brot), -sin(brot))
		var dirs := [fwd, -fwd, right, -right]
		for d_vec in dirs:
			var cand_xz: Vector2 = b_xz + (d_vec as Vector2) * snap_dist
			var cd2 := hit_xz.distance_squared_to(cand_xz)
			if cd2 >= best_cand_d2:
				continue
			# Reject candidate slots already occupied by another existing building
			var blocked := false
			for other_v in bldgs:
				var orec: Dictionary = other_v
				var opos: Vector3 = orec.get("pos", Vector3.ZERO)
				var orad: float = maxf(1.0, float(orec.get("radius", 2.5)))
				var min_sep := orad + pending_build_radius - 0.12
				if cand_xz.distance_squared_to(Vector2(opos.x, opos.z)) < min_sep * min_sep:
					blocked = true
					break
			if blocked:
				continue
			best_cand_d2 = cd2
			best_xz = cand_xz
			best_rot = brot
			found_snap = true

	if found_snap:
		var sy := world.sample_terrain_height(best_xz.x, best_xz.y)
		result["pos"] = Vector3(best_xz.x, sy, best_xz.y)
		result["rot"] = best_rot
		result["snapped"] = true
	return result


func _sim_supports_arg_count(method_name: String, target_count: int) -> bool:
	if world == null or world.sim_bridge == null:
		return false
	if not _sim_method_arg_counts.has(method_name):
		var max_args := -1
		for m in world.sim_bridge.get_method_list():
			if str(m.get("name", "")) == method_name:
				var a: Array = m.get("args", [])
				max_args = maxi(max_args, a.size())
		_sim_method_arg_counts[method_name] = max_args
	return int(_sim_method_arg_counts[method_name]) >= target_count


func _sim_call_cmd(method_name: String, base_args: Array, queued: bool) -> void:
	if world == null or world.sim_bridge == null:
		return
	var call_args := base_args.duplicate()
	if _sim_supports_arg_count(method_name, base_args.size() + 1):
		call_args.append(queued)
	world.sim_bridge.callv(method_name, call_args)


func _cmd_move(unit_ids: PackedInt32Array, x: float, z: float, attack_move: bool, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, x, z, attack_move]
		if queued:
			args.append(true)
		_send_net_cmd("move", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdMove", [unit_ids, x, z, attack_move], queued)


func _cmd_attack_unit(unit_ids: PackedInt32Array, target_uid: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, target_uid]
		if queued:
			args.append(true)
		_send_net_cmd("attack_unit", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdAttackUnit", [unit_ids, target_uid], queued)


func _cmd_attack_building(unit_ids: PackedInt32Array, target_bid: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, target_bid]
		if queued:
			args.append(true)
		_send_net_cmd("attack_building", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdAttackBuilding", [unit_ids, target_bid], queued)


func _cmd_hunt_animal(unit_ids: PackedInt32Array, animal_id: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, animal_id]
		if queued:
			args.append(true)
		_send_net_cmd("hunt_animal", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdHuntAnimal", [unit_ids, animal_id], queued)


func _cmd_gather(unit_ids: PackedInt32Array, res_id: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, res_id]
		if queued:
			args.append(true)
		_send_net_cmd("gather", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdGather", [unit_ids, res_id], queued)


func _cmd_gather_farm(unit_ids: PackedInt32Array, farm_bid: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, farm_bid]
		if queued:
			args.append(true)
		_send_net_cmd("gather_farm", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdGatherFarm", [unit_ids, farm_bid], queued)


func _cmd_build(unit_ids: PackedInt32Array, bldg_key: String, x: float, z: float, rot: float, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, bldg_key, x, z, rot]
		if queued:
			args.append(true)
		_send_net_cmd("build", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdBuild", [unit_ids, bldg_key, x, z, rot], queued)


func _cmd_repair(unit_ids: PackedInt32Array, bid: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, bid]
		if queued:
			args.append(true)
		_send_net_cmd("repair", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdRepair", [unit_ids, bid], queued)


func _cmd_garrison(unit_ids: PackedInt32Array, bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("garrison", [unit_ids, bid])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdGarrison(unit_ids, bid)


func _cmd_cast_brush(brush_key: String, x: float, z: float) -> void:
	if _is_net_client():
		_send_net_cmd("cast_brush", [brush_key, x, z])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdCastBrush(brush_key, x, z)


func _dispatch_cmd(cmd_name: String, args: Array) -> void:
	if _is_net_client():
		_send_net_cmd(cmd_name, args)
		return
	if world == null or world.sim_bridge == null:
		return
	match cmd_name:
		"cast_hero_skill":
			if args.size() >= 5:
				world.sim_bridge.CmdCastHeroSkill(int(args[0]), int(args[1]), float(args[2]), float(args[3]), int(args[4]))
		"cast_brush":
			if args.size() >= 3:
				world.sim_bridge.CmdCastBrush(str(args[0]), float(args[1]), float(args[2]))
		"move":
			if args.size() >= 4:
				world.sim_bridge.CmdMove(args[0] as PackedInt32Array, float(args[1]), float(args[2]), bool(args[3]))


func _cmd_cast_hero_skill(hero_id: int, slot_index: int, x: float, z: float, target_uid: int) -> void:
	_dispatch_cmd("cast_hero_skill", [hero_id, slot_index, x, z, target_uid])
