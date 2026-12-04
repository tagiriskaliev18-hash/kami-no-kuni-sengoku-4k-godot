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
signal build_preview_changed(valid: bool, reason: String, cost_text: String, screen_pos: Vector2)
signal toast_notice(msg: String, accent: Color)

const SHADER_SOBEL := "res://shaders/sobel_ink_post.gdshader"
const SHADER_BLUEPRINT := "res://shaders/build_blueprint.gdshader"
const SHADER_COMIC_DECAL := "res://shaders/comic_ability_decal.gdshader"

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
var target_dist: float = 54.0
var dist: float = 54.0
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

# RMB Hold-Drag Tactical Formation Projection & Freehand Sumi-e Drawing
var _rmb_dragging: bool = false
var _rmb_drag_active: bool = false
var _rmb_start_screen: Vector2 = Vector2.ZERO
var _rmb_start_world: Vector3 = Vector3.ZERO
var _rmb_draw_pts: PackedVector3Array = PackedVector3Array()
var _rmb_last_slots: Dictionary = {}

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
		{ "type": "line", "range": 17.0, "width": 2.6, "end_radius": 4.6, "clamp_to_cursor": true, "color": Color(1.0, 0.34, 0.08, 0.94), "name": "Пламя Кансая" },
		{ "type": "circle", "range": 38.0, "radius": 5.4, "color": Color(1.0, 0.847, 0.282, 0.92), "name": "Град Стрел" },
		{ "type": "self_aura", "range": 0.0, "radius": 5.0, "color": Color(1.0, 0.416, 0.133, 0.90), "name": "Разъединение с Драконом" },
	],
	30: [ # Hero Tanzen
		{ "type": "circle", "range": 13.5, "radius": 2.8, "color": Color(0.18, 0.82, 1.0, 0.92), "name": "Рассекающий Прыжок" },
		{ "type": "self_aura", "range": 0.0, "radius": 3.6, "color": Color(0.26, 0.88, 1.0, 0.92), "name": "Водоворот Клинка" },
		{ "type": "line", "range": 17.0, "width": 3.1, "end_radius": 3.1, "clamp_to_cursor": false, "color": Color(0.12, 0.72, 1.0, 0.94), "name": "Зов Цунами" },
		{ "type": "self_aura", "range": 0.0, "radius": 6.5, "color": Color(0.95, 0.14, 0.18, 0.92), "name": "Кровь Муджина" },
	],
	31: [ # Hero Yukihime
		{ "type": "line", "range": 15.0, "width": 2.4, "end_radius": 2.4, "clamp_to_cursor": false, "color": Color(0.68, 0.95, 1.0, 0.94), "name": "Ледяное Копьё" },
		{ "type": "self_aura", "range": 0.0, "radius": 7.5, "color": Color(0.76, 0.96, 1.0, 0.92), "name": "Покров Метели" },
		{ "type": "circle", "range": 16.0, "radius": 5.5, "color": Color(0.55, 0.90, 1.0, 0.92), "name": "Ледяной Шквал" },
		{ "type": "circle", "range": 14.0, "radius": 10.5, "color": Color(0.84, 0.98, 1.0, 0.94), "name": "Абсолютный Ноль" },
	],
}

# Active command mode state
var input_mode: int = InputMode.NORMAL
var pending_build_key: String = ""
var pending_build_radius: float = 2.5
var pending_build_rot: float = 0.0
var pending_sandbox_build: bool = false
var pending_sandbox_team: int = 0
var pending_brush_key: String = ""
var pending_brush_radius: float = 10.0
var pending_hero_id: int = -1
var pending_hero_slot: int = 0
var pending_skill_radius: float = 6.0
var pending_skill_spec: Dictionary = {}
var _skill_pulse_t: float = 0.0

# 3D visual helpers
var _build_ghost: Node3D
var _build_blueprint_root: Node3D
var _build_blueprint_mat: ShaderMaterial
var _wall_bp_mat_valid: ShaderMaterial
var _wall_bp_mat_snapped: ShaderMaterial
var _wall_bp_mat_blocked: ShaderMaterial
var _bp_cur_primary: Color = Color(0.18, 0.92, 0.58, 0.62)
var _bp_cur_rim: Color = Color(0.70, 1.0, 0.88, 1.0)
var _bp_cur_blocked: float = 0.0
var _build_blueprint_cache: Dictionary = {}
var _build_blueprint_active_key: String = ""
var _build_footprint_frame: Node3D
var _build_range_ring: MeshInstance3D
var _build_range_ring_mat: ShaderMaterial
var _ghost_rot_visual: float = 0.0
var _wall_drag_active: bool = false
var _wall_drag_snapped_start: bool = false
var _wall_drag_start: Vector3 = Vector3.ZERO
var _wall_drag_segments: Array[Dictionary] = []
var _wall_drag_ghosts: Array[Node3D] = []
var _disc_topology_cache: Dictionary = {}
var _last_build_reason: String = ""
var _last_shift_snap_bid: int = -1
var _target_decal: MeshInstance3D
var _target_decal_mat: ShaderMaterial
var _hero_range_ring: MeshInstance3D
var _hero_range_ring_mat: ShaderMaterial
var _hero_line_beam: MeshInstance3D
var _hero_line_beam_mat: ShaderMaterial
var _order_marker: Node3D
var _order_marker_ring: MeshInstance3D
var _order_marker_pin: MeshInstance3D
var _order_marker_chevrons: Array[MeshInstance3D] = []
var _order_marker_mat: StandardMaterial3D
var _order_marker_ring_mat: StandardMaterial3D
var _order_marker_life: float = 0.0
const ORDER_MARKER_DURATION := 0.65

# 2D Marquee Box Overlay
var _marquee_layer: CanvasLayer
var _marquee_rect: Panel

var _last_ground_hit: Vector3 = Vector3.ZERO
var _last_build_valid: bool = true
var _last_cursor_shape: int = Input.CURSOR_ARROW


func _exit_tree() -> void:
	if _last_cursor_shape != Input.CURSOR_ARROW:
		_last_cursor_shape = Input.CURSOR_ARROW
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _apply_cursor_shape(shape: int) -> void:
	if _last_cursor_shape != shape:
		_last_cursor_shape = shape
		Input.set_default_cursor_shape(shape as Input.CursorShape)


func setup(p_world: WorldController) -> void:
	world = p_world
	_build_camera_and_sobel()
	_build_3d_cursors()
	_build_marquee_overlay()

	var base := world.get_local_base_position()
	var cam_lim := _get_cam_pan_limit()
	target_focus = Vector3(clampf(base.x, -cam_lim, cam_lim), maxf(0.0, base.y), clampf(base.z, -cam_lim, cam_lim))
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
	if world.has_method("bind_fog_to_post_and_foliage"):
		world.call("bind_fog_to_post_and_foliage")
	if gs != null:
		gs.apply_to_scene(get_viewport(), world.env, world.sun, sobel_mat, world.terrain_mat, world.water_mat)


func _compute_zoom_pitch(d: float) -> float:
	# Smooth cinematic pitch adaptation: low heroic angle up close, tactical overhead when zoomed out
	var zoom_t := clampf((d - 8.0) / 96.0, 0.0, 1.0)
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

	# Animate dynamic converging 3D tactical crosshair + expanding shockwave ring + beacon pin
	if _order_marker_life > 0.0 and _order_marker != null:
		_order_marker_life -= dt
		if _order_marker_life <= 0.0:
			_order_marker.visible = false
		else:
			var prog := clampf(1.0 - (_order_marker_life / ORDER_MARKER_DURATION), 0.0, 1.0)
			var ease_out := 1.0 - pow(1.0 - prog, 3.0)
			var fade_a := (1.0 - smoothstep(0.42, 1.0, prog)) * 0.96
			# 4 sharp inward-pointing chevrons converging briskly toward center target!
			var chev_r := lerpf(1.52, 0.34, ease_out)
			var chev_spin := lerpf(0.28, 0.0, ease_out)
			for ci in range(_order_marker_chevrons.size()):
				var ang := float(ci) * (PI * 0.5) + chev_spin
				var ch_mi := _order_marker_chevrons[ci]
				ch_mi.position = Vector3(cos(ang) * chev_r, 0.04, sin(ang) * chev_r)
				ch_mi.rotation.y = -ang + PI * 0.5
				var csc := lerpf(1.15, 0.72, prog)
				ch_mi.scale = Vector3(csc, 1.0, csc)
			# Expanding outer ripple ring
			if _order_marker_ring != null:
				var ring_sc := lerpf(0.32, 1.85, ease_out)
				_order_marker_ring.scale = Vector3(ring_sc, 1.0, ring_sc)
			# Dropping vertical center compass needle
			if _order_marker_pin != null:
				var pin_y := lerpf(1.35, 0.24, ease_out)
				var pin_sc := lerpf(1.1, 0.35, prog)
				_order_marker_pin.position = Vector3(0.0, pin_y, 0.0)
				_order_marker_pin.scale = Vector3(pin_sc, pin_sc, pin_sc)
			if _order_marker_mat != null:
				_order_marker_mat.albedo_color.a = fade_a
			if _order_marker_ring_mat != null:
				_order_marker_ring_mat.albedo_color.a = (1.0 - prog) * 0.84

	# Safety release if RMB was released over a HUD control or outside viewport
	if _rmb_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_finish_rmb_drag(get_viewport().get_mouse_position(), Input.is_key_pressed(KEY_SHIFT))


func _unhandled_input(event: InputEvent) -> void:
	if world == null or camera == null:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if _is_text_input_focused():
			return
		var ke := event as InputEventKey
		var k := ke.keycode
		if k == KEY_ESCAPE:
			if _rmb_drag_active:
				_cancel_rmb_formation_drag()
				get_viewport().set_input_as_handled()
				return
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
			if world.has_method("can_manual_cycle_time_of_day") and world.can_manual_cycle_time_of_day():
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
		elif k == KEY_U and not ke.ctrl_pressed and not ke.alt_pressed:
			if try_cast_sunmo_gift():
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
			target_dist = clampf(target_dist * 0.87, 8.0, 104.0)
			target_pitch = _compute_zoom_pitch(target_dist)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_dist = clampf(target_dist * 1.15, 8.0, 104.0)
			target_pitch = _compute_zoom_pitch(target_dist)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _rmb_drag_active:
					_cancel_rmb_formation_drag()
					get_viewport().set_input_as_handled()
					return
				_on_left_press(mb.position, mb.shift_pressed)
			else:
				_on_left_release(mb.position, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if input_mode != InputMode.NORMAL:
					cancel_mode()
				elif not world.selected_unit_ids.is_empty():
					var hit0 := _raycast_ground(mb.position)
					_rmb_dragging = true
					_rmb_drag_active = false
					_rmb_start_screen = mb.position
					_rmb_start_world = hit0
					_rmb_draw_pts = PackedVector3Array([hit0])
					_rmb_last_slots = {}
				elif world.selected_building_id >= 0:
					_issue_building_rally_right_click(mb.position)
			else:
				if _rmb_dragging:
					_finish_rmb_drag(mb.position, mb.shift_pressed)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			target_yaw -= mm.relative.x * 0.0062
			_user_pitch_offset = clampf(_user_pitch_offset + mm.relative.y * 0.0052, -0.45, 0.45)
			target_pitch = _compute_zoom_pitch(target_dist)
		elif _rmb_dragging:
			_update_rmb_formation_drag(mm.position)
		elif _marquee_active:
			_marquee_end = mm.position
			_update_marquee_rect()
		else:
			_update_hover(mm.position)


# =============================================================================
# Public Command Modes & Minimap Helpers
# =============================================================================

func _get_cam_pan_limit() -> float:
	var ws: float = world.world_size if (world != null and world.world_size > 50.0) else 300.0
	return maxf(112.0, ws * 0.5 - 36.0)


func _clamp_focus_and_zoom() -> void:
	# Strictly clamp camera inside [-cam_lim, +cam_lim] & cap zoom-out near perimeter so raw map edge is NEVER visible!
	var cam_lim := _get_cam_pan_limit()
	target_focus.x = clampf(target_focus.x, -cam_lim, cam_lim)
	target_focus.z = clampf(target_focus.z, -cam_lim, cam_lim)
	var edge_d := maxf(absf(target_focus.x), absf(target_focus.z))
	var edge_t := smoothstep(cam_lim - 34.0, cam_lim, edge_d)
	var max_edge_dist := lerpf(98.0, 64.0, edge_t)
	if target_dist > max_edge_dist:
		target_dist = max_edge_dist
	var min_edge_pitch := lerpf(0.24, 0.46, edge_t)
	if target_pitch < min_edge_pitch:
		target_pitch = min_edge_pitch


func jump_to_world(world_pos: Vector3) -> void:
	var cam_lim := _get_cam_pan_limit()
	target_focus.x = clampf(world_pos.x, -cam_lim, cam_lim)
	target_focus.z = clampf(world_pos.z, -cam_lim, cam_lim)
	target_focus.y = maxf(0.0, world.sample_terrain_height(target_focus.x, target_focus.z))
	_clamp_focus_and_zoom()


func reset_camera_default(recenter_base: bool = false) -> void:
	target_yaw = 0.785398 # Classic crisp 45 deg isometric angle
	_user_pitch_offset = 0.0
	target_dist = 54.0
	target_pitch = _compute_zoom_pitch(target_dist)
	if recenter_base and world != null:
		jump_to_world(world.get_local_base_position())
	_clamp_focus_and_zoom()
	_play_ui_sound("ui_click")


func _is_training_sandbox() -> bool:
	if world != null and world.sim_bridge != null and world.sim_bridge.has_method("IsTrainingMode"):
		if bool(world.sim_bridge.call("IsTrainingMode")):
			return true
	var gs := get_node_or_null("/root/GameSettings")
	return gs != null and str(gs.mode).to_lower() == "training"


func _get_primary_selected_team() -> int:
	if world == null:
		return 0
	if not world.selected_unit_ids.is_empty():
		var rec := world.get_unit_record(world.selected_unit_ids[0])
		if not rec.is_empty():
			return int(rec.get("team", world.local_team))
	return world.local_team


func start_build_mode(bldg_key: String, footprint_radius: float) -> void:
	_notify_brush_overlay("")
	input_mode = InputMode.BUILD
	pending_build_key = bldg_key
	pending_build_radius = maxf(1.5, footprint_radius)
	pending_build_rot = 0.0
	pending_sandbox_build = false
	_apply_cursor_shape(Input.CURSOR_CROSS)
	mode_changed.emit("build", bldg_key)


func start_sandbox_build_mode(bldg_key: String, footprint_radius: float, team_id: int = 0) -> void:
	_notify_brush_overlay("")
	input_mode = InputMode.BUILD
	pending_build_key = bldg_key
	pending_build_radius = maxf(1.5, footprint_radius)
	pending_build_rot = 0.0
	pending_sandbox_build = true
	pending_sandbox_team = team_id
	_apply_cursor_shape(Input.CURSOR_CROSS)
	mode_changed.emit("sandbox_build", bldg_key)


func can_cast_sunmo_gift() -> bool:
	if world == null:
		return false
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and str(gs.mode).to_lower() == "training":
		return true
	var lp: Dictionary = world.get_local_player_dict() if world.has_method("get_local_player_dict") else {}
	if not bool(lp.get("sunmo_unlocked", false)):
		return false
	return float(lp.get("sunmo_cd", 0.0)) <= 0.05


func try_cast_sunmo_gift() -> bool:
	if not can_cast_sunmo_gift():
		_play_ui_sound("ui_click")
		return false
	_dispatch_cmd("cast_sunmo_gift", [])
	_spawn_order_marker(focus, Color(1.0, 0.88, 0.42))
	_play_ui_sound("brush_arm")
	return true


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
	_apply_cursor_shape(Input.CURSOR_CROSS)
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
		_play_ui_sound("ui_click")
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
	_apply_cursor_shape(Input.CURSOR_CROSS)
	mode_changed.emit("hero_skill", str(spec.get("name", "Слот %d" % (slot_index + 1))))


func cancel_mode() -> void:
	if _rmb_dragging or _rmb_drag_active:
		_cancel_rmb_formation_drag()
	if input_mode == InputMode.BRUSH or not pending_brush_key.is_empty():
		_notify_brush_overlay("")
	input_mode = InputMode.NORMAL
	pending_build_key = ""
	pending_sandbox_build = false
	pending_brush_key = ""
	pending_hero_id = -1
	pending_skill_spec = {}
	_wall_drag_active = false
	_wall_drag_segments.clear()
	_hide_wall_drag_ghosts()
	_last_shift_snap_bid = -1
	if _build_ghost != null:
		_build_ghost.visible = false
	if _build_range_ring != null:
		_build_range_ring.visible = false
	if _target_decal != null:
		_target_decal.visible = false
	if _hero_range_ring != null:
		_hero_range_ring.visible = false
	if _hero_line_beam != null:
		_hero_line_beam.visible = false
	build_preview_changed.emit(false, "", "", Vector2(-9999.0, -9999.0))
	_apply_cursor_shape(Input.CURSOR_ARROW)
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


func _is_allied_to_sel(team: int, sel_team: int) -> bool:
	if team == sel_team:
		return true
	if team < 0 or team >= 6 or world == null:
		return false
	if world.has_method("is_teams_allied"):
		return bool(world.call("is_teams_allied", sel_team, team))
	if sel_team == world.local_team and world.has_method("is_allied_team"):
		return bool(world.call("is_allied_team", team))
	return false


func _is_diplomacy_active() -> bool:
	return world != null and world.has_method("is_diplomacy_mode") and bool(world.call("is_diplomacy_mode"))


func _is_enemy_stealthed_hidden(rec: Dictionary) -> bool:
	if rec.is_empty() or world == null:
		return false
	var t: int = int(rec.get("team", -1))
	var k: int = int(rec.get("kind", -1))
	var fl: int = int(rec.get("flags", 0))
	return t != world.local_team and (k == 5 or k == 13) and (fl & (1 << 5)) != 0


func _is_valid_devour_target(uid: int, hero_pos: Vector3, max_range: float) -> bool:
	var rec := world.get_unit_record(uid)
	if rec.is_empty() or _is_enemy_stealthed_hidden(rec):
		return false
	var team: int = int(rec.get("team", -1))
	if _is_allied_to_sel(team, world.local_team) or team >= 6:
		return false
	var kind: int = int(rec.get("kind", -1))
	# Onijutsu Devour cannot swallow Altar Heroes, Daimyo, or Dragon Kansai!
	if kind == 8 or kind == 15 or kind == 16 or kind == 17 or kind == 22 or kind == 30 or kind == 31:
		return false
	var upos: Vector3 = rec.get("target_pos", Vector3.ZERO)
	return Vector2(upos.x - hero_pos.x, upos.z - hero_pos.z).length() <= max_range + 1.5


func _on_left_press(screen_pos: Vector2, shift: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	var queued: bool = shift or Input.is_key_pressed(KEY_SHIFT)
	match input_mode:
		InputMode.ATTACK_MOVE:
			if not world.selected_unit_ids.is_empty():
				var am_pick := _pick_entity_at(screen_pos)
				var am_type := str(am_pick["type"])
				var am_id := int(am_pick["id"])
				var sel_team := _get_primary_selected_team()
				if am_type == "unit":
					var urec := world.get_unit_record(am_id)
					var ut := int(urec.get("team", -1))
					var uk := int(urec.get("kind", -1))
					var is_allied_u := _is_allied_to_sel(ut, sel_team)
					var can_dip_betray_u := is_allied_u and (ut != sel_team) and _is_diplomacy_active()
					var suuiba_ids := _get_selected_suuibas()
					var cart_ids := _get_selected_ram_carts()
					if ut >= 0 and ut != 6 and ut != 7 and ut != 8:
						if uk == 32 and ut != sel_team:
							if not is_allied_u and not suuiba_ids.is_empty():
								var upos_s: Vector3 = urec.get("target_pos", hit)
								_cmd_attack_unit(suuiba_ids, am_id, queued)
								_spawn_order_marker(upos_s, Color(1.0, 0.24, 0.18))
								_play_selected_unit_order_sound()
								if not queued:
									cancel_mode()
								return
						elif (not is_allied_u or can_dip_betray_u) or (ut == sel_team and not cart_ids.is_empty()):
							var atk_ids := world.selected_unit_ids if (not is_allied_u or can_dip_betray_u) else cart_ids
							var upos: Vector3 = urec.get("target_pos", hit)
							_cmd_attack_unit(atk_ids, am_id, queued)
							_spawn_order_marker(upos, Color(1.0, 0.24, 0.18))
							_play_selected_unit_order_sound()
							if not queued:
								cancel_mode()
							return
				elif am_type == "building":
					var brec := world.get_building_record(am_id)
					var bt := int(brec.get("team", -1))
					var is_allied_b := _is_allied_to_sel(bt, sel_team)
					var can_dip_betray_b := is_allied_b and (bt != sel_team) and _is_diplomacy_active()
					var cart_ids_b := _get_selected_ram_carts()
					if bt >= 0 and bt != 6 and bt != 7 and bt != 8 and ((not is_allied_b or can_dip_betray_b) or (bt == sel_team and not cart_ids_b.is_empty())):
						var bpos: Vector3 = brec.get("pos", hit)
						var am_storm := (int(brec.get("flags", 0)) & 128) != 0
						var am_vills := _get_selected_villagers()
						if bt == sel_team and not cart_ids_b.is_empty():
							_cmd_attack_building(cart_ids_b, am_id, queued)
							_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
							_play_selected_unit_order_sound()
							if not queued:
								cancel_mode()
							return
						if bt == 9 and am_storm and not am_vills.is_empty():
							_cmd_repair(am_vills, am_id, queued)
							_spawn_order_marker(bpos, Color(0.35, 0.96, 0.56))
							_play_selected_unit_order_sound()
							if not queued:
								cancel_mode()
							return
						elif bt == 9:
							var am_combat := _get_selected_combat_units()
							if not am_combat.is_empty():
								_cmd_attack_building(am_combat, am_id, queued)
								_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
								_play_selected_unit_order_sound()
							else:
								_cmd_move(world.selected_unit_ids, bpos.x, bpos.z, false, queued)
								_spawn_order_marker(bpos, Color(0.34, 0.90, 1.0))
								_play_selected_unit_order_sound()
							if not queued:
								cancel_mode()
							return
						_cmd_attack_building(world.selected_unit_ids, am_id, queued)
						_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
						_play_selected_unit_order_sound()
						if not queued:
							cancel_mode()
						return
				_cmd_move(world.selected_unit_ids, hit.x, hit.z, true, queued)
				_spawn_order_marker(hit, Color(1.0, 0.28, 0.22))
				_play_selected_unit_order_sound()
			if not queued:
				cancel_mode()
			return
		InputMode.BUILD:
			var low_k := pending_build_key.to_lower()
			var is_wall_key := low_k.contains("wall")
			var build_hit := hit
			var build_rot := pending_build_rot
			var was_snapped := false
			if queued:
				var snap_info := _compute_shift_building_snap(hit, pending_build_key)
				if bool(snap_info["snapped"]):
					build_hit = snap_info["pos"] as Vector3
					var anchor_id: int = int(snap_info.get("anchor_id", -1))
					if anchor_id != _last_shift_snap_bid:
						build_rot = float(snap_info["rot"])
						pending_build_rot = build_rot
						_last_shift_snap_bid = anchor_id
					was_snapped = true
			elif is_wall_key or low_k.contains("gate"):
				var snap_info := _compute_magnetic_build_snap(hit)
				if bool(snap_info["snapped"]):
					build_hit = snap_info["pos"] as Vector3
					build_rot = float(snap_info["rot"])
					pending_build_rot = build_rot
					was_snapped = true
			if is_wall_key:
				# Start drag-to-draw Wall Line (release places 1..16 snapped wall segments cleanly!)
				_wall_drag_active = true
				_wall_drag_snapped_start = was_snapped
				_wall_drag_start = build_hit
				_wall_drag_segments = [{ "pos": build_hit, "rot": build_rot, "valid": _validate_build_spot(build_hit, pending_build_key)["ok"] }]
				return
			var check := _validate_build_spot(build_hit, pending_build_key)
			if bool(check["ok"]) and not pending_build_key.is_empty():
				_place_single_building(build_hit, build_rot, queued, was_snapped)
			else:
				_play_ui_sound("ui_click")
				return
			# While Shift is held, keep BUILD ghost placement active so players can FIFO-queue multiple buildings!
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
			_play_ui_sound("ui_click")
			cancel_mode()
			return

	_marquee_active = true
	_marquee_start = screen_pos
	_marquee_end = screen_pos
	_update_marquee_rect()


func _on_left_release(screen_pos: Vector2, shift: bool) -> void:
	if _wall_drag_active and input_mode == InputMode.BUILD:
		_wall_drag_active = false
		var queued_w: bool = shift or Input.is_key_pressed(KEY_SHIFT)
		var placed_any := false
		for idx in range(_wall_drag_segments.size()):
			var seg: Dictionary = _wall_drag_segments[idx]
			if not bool(seg.get("valid", false)):
				continue
			var sp: Vector3 = seg["pos"] as Vector3
			var sr: float = float(seg["rot"])
			_place_single_building(sp, sr, queued_w or placed_any, idx > 0)
			placed_any = true
		_wall_drag_segments.clear()
		_hide_wall_drag_ghosts()
		if not queued_w:
			cancel_mode()
		return
	if not _marquee_active:
		return
	_marquee_active = false
	_marquee_rect.visible = false

	var drag_dist := _marquee_start.distance_to(screen_pos)
	if drag_dist > 8.0:
		_select_units_in_marquee(Rect2(_marquee_start, Vector2.ZERO).expand(screen_pos), shift)
		return

	# Single click selection / universal 6-class object inspection
	var picked := _pick_entity_at(screen_pos)
	var ptype: String = str(picked["type"])
	var pid: int = int(picked["id"])
	var now := Time.get_ticks_msec()
	if ptype == "unit":
		var uid: int = pid
		var rec := world.get_unit_record(uid)
		var is_dbl := (uid == _last_click_unit_id and (now - _last_click_msec) < 380)
		_last_click_unit_id = uid
		_last_click_msec = now
		var uteam: int = int(rec.get("team", -1))
		var can_dbl := (uteam == world.local_team) or (_is_training_sandbox() and uteam >= 0 and uteam <= 4)

		if is_dbl and can_dbl:
			_select_all_on_screen_same_kind(int(rec.get("kind", -1)), uteam)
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
		_play_selected_unit_select_sound()
	elif ptype == "building":
		world.set_selection(PackedInt32Array(), pid)
		_play_ui_sound("ui_click")
	elif ptype == "resource" or ptype == "animal" or ptype == "treasure" or ptype == "sacred_site":
		world.set_inspected_entity(ptype, pid)
		_play_ui_sound("ui_click")
	else:
		if not shift:
			world.set_selection(PackedInt32Array(), -1)


func _select_units_in_marquee(rect: Rect2, shift: bool) -> void:
	var result := PackedInt32Array(world.selected_unit_ids) if shift else PackedInt32Array()
	var enemy_hits := PackedInt32Array()
	var is_sandbox := _is_training_sandbox()
	var recs := world.get_all_unit_records()
	for uid in recs.keys():
		var rec: Dictionary = recs[uid]
		var uteam: int = int(rec.get("team", -1))
		var is_mine := (uteam == world.local_team)
		var is_sandbox_enemy := is_sandbox and (uteam >= 0 and uteam <= 4 and not is_mine)
		if not is_mine and not is_sandbox_enemy:
			continue
		var node: Node3D = rec["node"]
		if node == null or not node.visible or camera.is_position_behind(node.position):
			continue
		var sp := camera.unproject_position(node.position + Vector3(0, 0.9, 0))
		if rect.has_point(sp):
			if is_mine:
				if not result.has(uid):
					result.append(uid)
			elif is_sandbox_enemy:
				if not enemy_hits.has(uid):
					enemy_hits.append(uid)
	# In Training Sandbox: if the box caught no local units, allow selecting & commanding enemy squads!
	if result.is_empty() and not enemy_hits.is_empty():
		result = enemy_hits
	world.set_selection(result, -1)
	if not result.is_empty():
		_play_selected_unit_select_sound()


func _select_all_on_screen_same_kind(unit_kind: int, target_team: int = -1) -> void:
	var want_team: int = world.local_team if target_team < 0 else target_team
	var vp_rect := get_viewport().get_visible_rect()
	var result := PackedInt32Array()
	var recs := world.get_all_unit_records()
	for uid in recs.keys():
		var rec: Dictionary = recs[uid]
		if int(rec.get("team", -1)) != want_team or int(rec.get("kind", -1)) != unit_kind:
			continue
		var node: Node3D = rec["node"]
		if node == null or not node.visible or camera.is_position_behind(node.position):
			continue
		var sp := camera.unproject_position(node.position + Vector3(0, 0.9, 0))
		if vp_rect.has_point(sp):
			result.append(uid)
	world.set_selection(result, -1)


func _issue_context_right_click(screen_pos: Vector2, shift_override: bool = false) -> void:
	if world.selected_unit_ids.is_empty():
		return

	var queued: bool = shift_override or Input.is_key_pressed(KEY_SHIFT)
	var picked := _pick_entity_at(screen_pos, true)
	var ptype: String = str(picked["type"])
	var pid: int = int(picked["id"])
	var hit := _raycast_ground(screen_pos)
	var villagers := _get_selected_villagers()
	var sel_team := _get_primary_selected_team()

	# Anti-miss melee brawl assist: if RMB landed on our own overlapping soldier or ground right under an enemy,
	# still lock onto a hostile enemy unit under the cursor instead of ignoring the click or marching into them!
	if ptype == "" or (ptype == "unit" and int(world.get_unit_record(pid).get("team", -1)) == sel_team):
		var hostile_uid := _pick_visible_unit_screen_priority(screen_pos, 32.0, true, sel_team)
		if hostile_uid >= 0:
			var hrec := world.get_unit_record(hostile_uid)
			var ht := int(hrec.get("team", -1))
			if ht != sel_team and not _is_allied_to_sel(ht, sel_team) and ht != 6 and ht != 7 and ht != 8:
				ptype = "unit"
				pid = hostile_uid

	if ptype == "unit":
		var tid: int = pid
		var rec := world.get_unit_record(tid)
		var t_team: int = int(rec.get("team", -1))
		var upos: Vector3 = rec.get("target_pos", hit)
		if t_team == 6 or t_team == 7 or t_team == 8:
			# Peaceful neutral / quest NPC: walk right up to speak or escort (NEVER accidentally attack!)
			_cmd_move(world.selected_unit_ids, upos.x, upos.z, false, queued)
			_spawn_order_marker(upos, Color(0.34, 0.90, 1.0))
			_play_selected_unit_order_sound()
			return
		elif t_team == 9:
			# Peaceful Peasant (team == 9 / NeutralPeasants, kind == 29):
			var combat_units := _get_selected_combat_units()
			if not combat_units.is_empty():
				_cmd_attack_unit(combat_units, tid, queued)
				_spawn_order_marker(upos, Color(1.0, 0.24, 0.18))
				_play_selected_unit_order_sound()
			else:
				_cmd_move(world.selected_unit_ids, upos.x, upos.z, false, queued)
				_spawn_order_marker(upos, Color(0.34, 0.90, 1.0))
				_play_selected_unit_order_sound()
			return
		elif _is_allied_to_sel(t_team, sel_team):
			# Allies & Diplomacy Partners: passive RMB NEVER attacks (use explicit [A]-click in Diplomacy to betray!)
			if t_team != sel_team:
				_cmd_move(world.selected_unit_ids, upos.x, upos.z, false, queued)
				_spawn_order_marker(upos, Color(0.28, 0.78, 1.0))
				_play_selected_unit_order_sound()
			return
		elif t_team != sel_team:
			if int(rec.get("kind", -1)) == 32:
				var suuibas := _get_selected_suuibas()
				if not suuibas.is_empty():
					_cmd_attack_unit(suuibas, tid, queued)
					_spawn_order_marker(upos, Color(1.0, 0.24, 0.18))
					_play_selected_unit_order_sound()
				else:
					_cmd_move(world.selected_unit_ids, upos.x, upos.z, false, queued)
					_spawn_order_marker(upos, Color(0.36, 0.96, 0.68))
					_play_selected_unit_order_sound()
				return
			_cmd_attack_unit(world.selected_unit_ids, tid, queued)
			_spawn_order_marker(upos, Color(1.0, 0.24, 0.18))
			_play_selected_unit_order_sound()
			return

	elif ptype == "building":
		var bid: int = pid
		var rec := world.get_building_record(bid)
		var bpos: Vector3 = rec.get("pos", hit)
		var bteam: int = int(rec.get("team", -1))
		var bflags: int = int(rec.get("flags", 0))
		var storm_damaged := (bflags & 128) != 0
		var combat_units := _get_selected_combat_units()
		# Weather-damaged cracked neutral village / enterprise building -> Villagers right-click to repair!
		if bteam == 9 and storm_damaged and not villagers.is_empty():
			_cmd_repair(villagers, bid, queued)
			_spawn_order_marker(bpos, Color(0.35, 0.96, 0.56))
			_play_selected_unit_order_sound()
			return
		var ent := world.get_enterprise_for_building(bid)
		var ent_id: int = int(rec.get("enterprise_id", int(ent.get("id", -1))))
		if not ent.is_empty() or ent_id >= 0:
			var estatus: int = int(ent.get("status", 0))
			var ally_t: int = int(ent.get("allied_team", -1))
			if estatus == 2 and ally_t == sel_team and not villagers.is_empty():
				# Allied Neutral Enterprise -> dispatch fast +35% gather_enterprise directly!
				var eid_use: int = int(ent.get("id", ent_id))
				_cmd_gather_enterprise(villagers, eid_use, queued)
				var ek: int = int(ent.get("kind", 0))
				var ecol := Color(0.30, 0.94, 0.56) if ek == 0 else (Color(1.0, 0.84, 0.28) if ek == 1 else Color(0.76, 0.92, 0.36))
				_spawn_order_marker(bpos, ecol)
				_play_selected_unit_order_sound()
				return
			elif bteam == 9 and not combat_units.is_empty():
				_cmd_attack_building(combat_units, bid, queued)
				_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
				_play_selected_unit_order_sound()
				return
			elif bteam == 6 or bteam == 7 or bteam == 8 or bteam == 9:
				# Peaceful neutral enterprise (villagers only) -> walk right up to talk/help
				_cmd_move(world.selected_unit_ids, bpos.x, bpos.z, false, queued)
				_spawn_order_marker(bpos, Color(0.34, 0.90, 1.0))
				_play_selected_unit_order_sound()
				return

		if bteam == 9:
			if not combat_units.is_empty():
				_cmd_attack_building(combat_units, bid, queued)
				_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
				_play_selected_unit_order_sound()
			else:
				_cmd_move(world.selected_unit_ids, bpos.x, bpos.z, false, queued)
				_spawn_order_marker(bpos, Color(0.34, 0.90, 1.0))
				_play_selected_unit_order_sound()
			return
		elif bteam == 6 or bteam == 7 or bteam == 8:
			# Peaceful Edoia / Shumon / Quest building -> approach peacefully!
			_cmd_move(world.selected_unit_ids, bpos.x, bpos.z, false, queued)
			_spawn_order_marker(bpos, Color(0.34, 0.90, 1.0))
			_play_selected_unit_order_sound()
			return
		elif _is_allied_to_sel(bteam, sel_team) and bteam != sel_team:
			# Allied / Diplomacy Partner building: repair with villagers if damaged, else move/guard (never passive attack!)
			var bhp_al: float = float(rec.get("hp", 1.0))
			var bmhp_al: float = float(rec.get("max_hp", 1.0))
			var bcon_al := (bflags & 1) != 0
			if not villagers.is_empty() and (not bcon_al or bhp_al < bmhp_al * 0.99):
				_cmd_repair(villagers, bid, queued)
				_spawn_order_marker(bpos, Color(0.28, 0.78, 1.0))
			else:
				_cmd_move(world.selected_unit_ids, bpos.x, bpos.z, false, queued)
				_spawn_order_marker(bpos, Color(0.28, 0.78, 1.0))
			_play_selected_unit_order_sound()
			return
		elif bteam != sel_team:
			_cmd_attack_building(world.selected_unit_ids, bid, queued)
			_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
			_play_selected_unit_order_sound()
			return
		else:
			var kind: int = int(rec.get("kind", -1))
			var hp: float = float(rec.get("hp", 1.0))
			var max_hp: float = float(rec.get("max_hp", 1.0))
			var constructed := (int(rec.get("flags", 0)) & 1) != 0
			if not villagers.is_empty() and (not constructed or hp < max_hp * 0.99):
				_cmd_repair(villagers, bid, queued)
				_spawn_order_marker(bpos, Color(0.35, 0.95, 0.55))
				_play_selected_unit_order_sound()
				return
			elif kind == 5 and not villagers.is_empty(): # Rice Farm
				_cmd_gather_farm(villagers, bid, queued)
				_spawn_order_marker(bpos, Color(0.76, 0.92, 0.36))
				_play_selected_unit_order_sound()
				return
			else:
				_cmd_garrison(world.selected_unit_ids, bid)
				_spawn_order_marker(bpos, Color(0.45, 0.85, 1.0))
				_play_selected_unit_order_sound()
				return

	elif ptype == "animal":
		var arec := world.get_animal_record(pid)
		var apos: Vector3 = arec.get("target_pos", hit)
		var akind: int = int(arec.get("kind", 7))
		var is_dead_carcass: bool = bool(arec.get("dead", false))
		if akind == 9 and not is_dead_carcass:
			# Sacred Amaterasu Wolf -> approach for blessing instead of accidental attack!
			_cmd_move(world.selected_unit_ids, apos.x, apos.z, false, queued)
			_spawn_order_marker(apos, Color(0.34, 0.90, 1.0))
			_play_selected_unit_order_sound()
			return
		_cmd_hunt_animal(world.selected_unit_ids, pid, queued)
		var hcol := Color(0.76, 0.92, 0.36) if is_dead_carcass else (Color(0.96, 0.24, 0.18) if (akind == 14 or akind >= 10) else Color(1.0, 0.56, 0.20))
		_spawn_order_marker(apos, hcol)
		_play_selected_unit_order_sound()
		return

	elif ptype == "treasure":
		var trec := world.get_treasure_record(pid)
		var tpos: Vector3 = trec.get("pos", hit)
		_cmd_move(world.selected_unit_ids, tpos.x, tpos.z, false, queued)
		_spawn_order_marker(tpos, Color(1.0, 0.84, 0.28))
		_play_selected_unit_order_sound()
		return

	elif ptype == "sacred_site":
		var srec := world.get_sacred_site_record(pid)
		var sx: float = float(srec.get("x", hit.x))
		var sz: float = float(srec.get("z", hit.z))
		var spos := Vector3(sx, world.sample_terrain_height(sx, sz), sz)
		_cmd_move(world.selected_unit_ids, sx, sz, false, queued)
		_spawn_order_marker(spos, Color(0.34, 0.90, 1.0))
		_play_selected_unit_order_sound()
		return

	# Check exact picked resource OR nearby resource node for villager gathering
	if not villagers.is_empty():
		var res_id := pid if ptype == "resource" else world.find_nearest_resource_id(hit, 3.8)
		if res_id >= 0:
			_cmd_gather(villagers, res_id, queued)
			var rrec := world.get_resource_record(res_id)
			var rpos: Vector3 = rrec.get("pos", hit)
			var rk: int = int(rrec.get("kind", 0))
			var rcol := Color(0.30, 0.94, 0.56) # Jade Emerald (wood)
			if rk == 4:
				rcol = Color(1.0, 0.84, 0.28) # Radiant Amber Gold (gold)
			elif rk == 5:
				rcol = Color(0.68, 0.80, 0.95) # Steel Slate (stone)
			elif rk == 6:
				rcol = Color(0.76, 0.92, 0.36) # Harvest Lime (berries)
			_spawn_order_marker(rpos, rcol)
			_play_selected_unit_order_sound()
			return

	# Default ground move
	_cmd_move(world.selected_unit_ids, hit.x, hit.z, false, queued)
	_spawn_order_marker(hit, Color(0.36, 0.96, 0.68))
	_play_selected_unit_order_sound()


func _issue_building_rally_right_click(screen_pos: Vector2) -> void:
	var bid := world.selected_building_id
	if bid < 0 or world.sim_bridge == null:
		return
	var brec := world.get_building_record(bid)
	if brec.is_empty():
		return
	var bteam := int(brec.get("team", -1))
	if bteam != world.local_team:
		return
	var bkind := int(brec.get("kind", -1))
	# Check if building can produce units (TownCenter=0, Barracks=6, ArcheryRange=7, Stable=8, Dojo=10, Castle=15, HeroAltar=16, DemonBarracks=17, Harbor/Shrine if trainable)
	var can_rally := bkind in [0, 6, 7, 8, 10, 15, 16, 17, 18]
	if not can_rally and bkind >= 0 and bkind < world.buildings_meta.size():
		var bm: Dictionary = world.buildings_meta[bkind]
		var tr_v: Variant = bm.get("trainable", bm.get("trainable_units", []))
		if tr_v is Array and not (tr_v as Array).is_empty():
			can_rally = true
	if not can_rally:
		return

	var picked := _pick_entity_at(screen_pos)
	var ptype := str(picked["type"])
	var pid := int(picked["id"])
	var hit := _raycast_ground(screen_pos)

	var r_kind := 0
	var r_tid := 0
	var target_pos := hit
	var marker_col := Color(0.36, 0.96, 0.68)
	var notice_txt := "Точка сбора установлена"

	if ptype == "resource" or (ptype.is_empty() and world.find_nearest_resource_id(hit, 3.6) >= 0):
		var res_id := pid if ptype == "resource" else world.find_nearest_resource_id(hit, 3.6)
		var rrec := world.get_resource_record(res_id)
		if not rrec.is_empty():
			r_kind = 1
			r_tid = res_id
			target_pos = rrec.get("pos", hit)
			var rk := int(rrec.get("kind", 0))
			if rk == 4:
				marker_col = Color(1.0, 0.84, 0.28)
				notice_txt = "Флажок сбора: добыча золота"
			elif rk == 5:
				marker_col = Color(0.68, 0.82, 0.96)
				notice_txt = "Флажок сбора: добыча камня"
			elif rk == 6:
				marker_col = Color(0.76, 0.92, 0.36)
				notice_txt = "Флажок сбора: сбор ягод"
			else:
				marker_col = Color(0.30, 0.94, 0.56)
				notice_txt = "Флажок сбора: рубка дерева"
	elif ptype == "building" and pid != bid:
		var tb := world.get_building_record(pid)
		if not tb.is_empty():
			r_kind = 2
			r_tid = pid
			target_pos = tb.get("pos", hit)
			var tb_kind := int(tb.get("kind", -1))
			if int(tb.get("team", -1)) == bteam and tb_kind == 5:
				marker_col = Color(0.76, 0.92, 0.36)
				notice_txt = "Флажок сбора: работа на рисовом поле"
			elif int(tb.get("team", -1)) == bteam:
				marker_col = Color(0.38, 0.92, 0.60)
				notice_txt = "Флажок сбора: стройка / ремонт"
			else:
				marker_col = Color(1.0, 0.30, 0.24)
				notice_txt = "Флажок сбора: штурм постройки"
	elif ptype == "animal":
		var arec := world.get_animal_record(pid)
		if not arec.is_empty():
			r_kind = 3
			r_tid = pid
			target_pos = arec.get("target_pos", hit)
			marker_col = Color(1.0, 0.58, 0.22)
			notice_txt = "Флажок сбора: охота"
	elif ptype == "unit":
		var urec := world.get_unit_record(pid)
		if not urec.is_empty():
			r_kind = 4
			r_tid = pid
			target_pos = urec.get("target_pos", hit)
			marker_col = Color(1.0, 0.28, 0.22) if int(urec.get("team", -1)) != bteam else Color(0.38, 0.90, 1.0)
			notice_txt = "Флажок сбора на отряд"

	if r_kind != 0:
		if _is_net_client():
			_dispatch_cmd("set_rally_target", [bid, target_pos.x, target_pos.z, r_kind, r_tid])
		elif world.sim_bridge.has_method("CmdSetRallyTarget"):
			world.sim_bridge.call("CmdSetRallyTarget", bid, target_pos.x, target_pos.z, r_kind, r_tid)
		else:
			world.sim_bridge.CmdSetRallyPoint(bid, target_pos.x, target_pos.z)
	else:
		if _is_net_client():
			_dispatch_cmd("set_rally_point", [bid, target_pos.x, target_pos.z])
		else:
			world.sim_bridge.CmdSetRallyPoint(bid, target_pos.x, target_pos.z)
	_spawn_order_marker(target_pos, marker_col)
	toast_notice.emit(notice_txt, marker_col)


func _is_entity_pickable_visible(entity_type: String, entity_id: int) -> bool:
	match entity_type:
		"unit":
			var urec := world.get_unit_record(entity_id)
			if _is_enemy_stealthed_hidden(urec):
				return false
			var n: Node3D = urec.get("node", null)
			return n != null and is_instance_valid(n) and n.visible
		"animal":
			var arec := world.get_animal_record(entity_id)
			var n: Node3D = arec.get("node", null)
			return n != null and is_instance_valid(n) and n.visible
		"building":
			var brec := world.get_building_record(entity_id)
			var n: Node3D = brec.get("node", null)
			return n != null and is_instance_valid(n) and n.visible
		"treasure":
			var trec := world.get_treasure_record(entity_id)
			return not trec.is_empty() and bool(trec.get("explored", false))
		"sacred_site":
			return not world.get_sacred_site_record(entity_id).is_empty()
		"resource":
			var rrec := world.get_resource_record(entity_id)
			return not rrec.is_empty() and bool(rrec.get("explored", false))
	return false


func _dist_sq_point_to_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 <= 0.0001:
		return p.distance_squared_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_squared_to(a + ab * t)


func _pick_visible_unit_screen_priority(screen_pos: Vector2, max_px: float = 24.0, prefer_hostile: bool = false, sel_team: int = -1) -> int:
	# ALWAYS let visible soldiers/villagers/heroes win over giant building hitboxes (Town Center / Castle roofs)!
	var best_uid := -1
	var best_score := 1e12
	var cam_pos := camera.global_position
	var local_t := world.local_team if sel_team < 0 else sel_team
	var u_recs := world.get_all_unit_records()
	for uid_var in u_recs.keys():
		var rec: Dictionary = u_recs[uid_var]
		if _is_enemy_stealthed_hidden(rec):
			continue
		var node: Node3D = rec.get("node", null)
		if node == null or not is_instance_valid(node) or not node.visible:
			continue
		if float(rec.get("hp", 1.0)) <= 0.0:
			continue
		var upos := node.position
		if camera.is_position_behind(upos + Vector3(0.0, 0.8, 0.0)):
			continue
		var kind := int(rec.get("kind", 0))
		var is_big := kind in [4, 8, 11, 15, 16, 17, 18, 19, 20, 21, 22, 28, 30, 31, 32]
		var head_h := 2.05 if is_big else 1.65
		var rad_px := (max_px + 6.0) if is_big else max_px
		var sp_bot := camera.unproject_position(upos + Vector3(0.0, 0.12, 0.0))
		var sp_top := camera.unproject_position(upos + Vector3(0.0, head_h, 0.0))
		var d2 := _dist_sq_point_to_segment_2d(screen_pos, sp_bot, sp_top)
		if d2 <= rad_px * rad_px:
			var cam_d := cam_pos.distance_to(upos)
			var ut := int(rec.get("team", -1))
			var team_bias := 0.0
			if prefer_hostile:
				# On RMB attack clicks, strongly favor hostile enemies over friendly units blocking the cursor!
				if ut != local_t and not _is_allied_to_sel(ut, local_t) and ut != 6 and ut != 7 and ut != 8:
					team_bias = -140.0
				elif ut == local_t:
					team_bias = 120.0
			else:
				team_bias = -32.0 if ut == local_t else 0.0
			var score := d2 + cam_d * 0.25 + team_bias
			if score < best_score:
				best_score = score
				best_uid = int(uid_var)
	return best_uid


func _pick_entity_at(screen_pos: Vector2, prefer_hostile: bool = false) -> Dictionary:
	# 0. STRICT UNIT-FIRST PRIORITY: a visible soldier/villager/hero standing near or behind a Town Center
	# or Castle roof MUST ALWAYS win hover & click over the building's PickCollider!
	var prio_uid := _pick_visible_unit_screen_priority(screen_pos, 28.0 if prefer_hostile else 22.0, prefer_hostile)
	if prio_uid >= 0:
		return { "type": "unit", "id": prio_uid }

	# 1. Layer-2 PickCollider physics raycast (Units, Animals, Buildings, Treasures, Sacred Sites)
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 280.0, 2)
		query.collide_with_areas = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit.has("collider"):
			var col: Object = hit["collider"]
			if col != null and col.has_meta("entity_type"):
				var et := str(col.get_meta("entity_type"))
				var eid := int(col.get_meta("entity_id"))
				if _is_entity_pickable_visible(et, eid):
					return { "type": et, "id": eid }

	# 2. Priority screen-space proximity fallback: Units -> Animals -> Buildings -> Treasures -> Sacred Sites -> Resources
	var best_type := ""
	var best_id := -1
	var best_d2 := 26.0 * 26.0
	var fallback_uid := _pick_visible_unit_screen_priority(screen_pos, 26.0)
	if fallback_uid >= 0:
		best_type = "unit"; best_id = fallback_uid

	if best_id < 0:
		best_d2 = 34.0 * 34.0
		for aid in world.get_all_animal_records().keys():
			var rec: Dictionary = world.get_animal_record(aid)
			var node: Node3D = rec["node"]
			if node == null or not node.visible or camera.is_position_behind(node.position):
				continue
			var ak: int = int(rec.get("kind", 7))
			var is_dead_a: bool = bool(rec.get("dead", false))
			var lim := 36.0 if (ak == 14 or ak == 9) else (34.0 if is_dead_a else 28.0)
			var pick_y := 0.35 if is_dead_a else 0.9
			var sp := camera.unproject_position(node.position + Vector3(0, pick_y, 0))
			var d2 := sp.distance_squared_to(screen_pos)
			if d2 < minf(best_d2, lim * lim):
				best_d2 = d2; best_type = "animal"; best_id = int(aid)

	if best_id < 0:
		best_d2 = 42.0 * 42.0
		for bid in world.get_all_building_records().keys():
			var rec: Dictionary = world.get_building_record(bid)
			var bnode: Node3D = rec["node"]
			if bnode == null or not bnode.visible:
				continue
			var bpos: Vector3 = rec["pos"]
			if camera.is_position_behind(bpos):
				continue
			var sp := camera.unproject_position(bpos + Vector3(0, 1.8, 0))
			var d2 := sp.distance_squared_to(screen_pos)
			if d2 < best_d2:
				best_d2 = d2; best_type = "building"; best_id = int(bid)

	if best_id < 0:
		best_d2 = 28.0 * 28.0
		for tid in world.get_all_treasure_records().keys():
			var trec: Dictionary = world.get_treasure_record(tid)
			if not bool(trec.get("explored", false)):
				continue
			var tpos: Vector3 = trec["pos"]
			if camera.is_position_behind(tpos):
				continue
			var sp := camera.unproject_position(tpos + Vector3(0, 0.75, 0))
			var d2 := sp.distance_squared_to(screen_pos)
			if d2 < best_d2:
				best_d2 = d2; best_type = "treasure"; best_id = int(tid)

	if best_id < 0:
		best_d2 = 38.0 * 38.0
		for sv in world.get_sacred_sites():
			if not (sv is Dictionary):
				continue
			var s: Dictionary = sv as Dictionary
			var sx: float = float(s.get("x", 0.0))
			var sz: float = float(s.get("z", 0.0))
			var sy: float = float(s.get("y", world.sample_terrain_height(sx, sz)))
			var spos := Vector3(sx, sy, sz)
			if camera.is_position_behind(spos):
				continue
			var sp := camera.unproject_position(spos + Vector3(0, 2.4, 0))
			var d2 := sp.distance_squared_to(screen_pos)
			if d2 < best_d2:
				best_d2 = d2; best_type = "sacred_site"; best_id = int(s.get("id", -1))

	if best_id < 0:
		# 3D Ray-to-Cylinder + tight screen-space picking for EVERY individual tree, mine & berry bush!
		var res_pick := _pick_resource_ray_or_screen(origin, dir, screen_pos)
		if res_pick >= 0:
			best_type = "resource"
			best_id = res_pick

	return { "type": best_type, "id": best_id }


func _pick_resource_ray_or_screen(origin: Vector3, dir: Vector3, screen_pos: Vector2) -> int:
	var res_recs := world.get_all_resource_records()
	if res_recs.is_empty():
		return -1

	var dx := dir.x
	var dz := dir.z
	var d_xz_sq := dx * dx + dz * dz
	var inv_d_xz_sq := 1.0 / maxf(d_xz_sq, 0.00001)
	var inv_d_xz := 1.0 / maxf(sqrt(d_xz_sq), 0.001)

	var best_ray_id := -1
	var best_ray_t := 260.0
	var best_scr_id := -1
	var best_scr_d2 := 24.0 * 24.0

	for rid_v in res_recs.keys():
		var rrec: Dictionary = res_recs[rid_v]
		if not bool(rrec.get("explored", false)):
			continue
		var pos: Vector3 = rrec["pos"]
		if camera.is_position_behind(pos):
			continue

		var rk: int = int(rrec.get("kind", 0))
		var sc: float = float(rrec.get("scale", 1.0))
		var r_cyl := 1.32 * sc
		var h_cyl := 4.65 * sc
		if rk == 4 or rk == 5: # Gold / Stone outcrop
			r_cyl = 1.78 * sc
			h_cyl = 2.55 * sc
		elif rk == 6: # Berry bush
			r_cyl = 1.25 * sc
			h_cyl = 1.65 * sc

		# Fast 3D vertical cylinder intersection along camera ray (front-most tree wins!)
		var ox := origin.x - pos.x
		var oz := origin.z - pos.z
		var t_mid := -(ox * dx + oz * dz) * inv_d_xz_sq
		if t_mid > 0.2 and t_mid < best_ray_t + r_cyl:
			var px := ox + dx * t_mid
			var pz := oz + dz * t_mid
			var perp_d2 := px * px + pz * pz
			if perp_d2 <= r_cyl * r_cyl:
				var half_ch := sqrt(maxf(0.0, r_cyl * r_cyl - perp_d2)) * inv_d_xz
				var t0 := maxf(0.2, t_mid - half_ch)
				var t1 := t_mid + half_ch
				var y0 := origin.y + dir.y * t0
				var y1 := origin.y + dir.y * t1
				var ymin := minf(y0, y1)
				var ymax := maxf(y0, y1)
				if ymax >= pos.y - 0.15 and ymin <= pos.y + h_cyl:
					if t0 < best_ray_t:
						best_ray_t = t0
						best_ray_id = int(rid_v)
					continue

		if best_ray_id < 0:
			var sp := camera.unproject_position(pos + Vector3(0.0, h_cyl * 0.42, 0.0))
			var sd2 := sp.distance_squared_to(screen_pos)
			if sd2 < best_scr_d2:
				best_scr_d2 = sd2
				best_scr_id = int(rid_v)

	return best_ray_id if best_ray_id >= 0 else best_scr_id


func _update_hover(screen_pos: Vector2) -> void:
	var prev_type := world.hovered_entity_type
	var prev_id := world.hovered_entity_id
	var picked := _pick_entity_at(screen_pos)
	var htype := str(picked["type"])
	var hid := int(picked["id"])
	world.hovered_entity_type = htype
	world.hovered_entity_id = hid

	if (htype != prev_type or hid != prev_id) and (htype == "resource" or prev_type == "resource"):
		world.refresh_resource_hover_pop()

	if htype != prev_type or hid != prev_id or not htype.is_empty():
		world.hover_entity_changed.emit(htype, hid, screen_pos)

	_refresh_hover_cursor(htype, hid)


func _refresh_hover_cursor(htype: String, hid: int) -> void:
	if input_mode != InputMode.NORMAL:
		_apply_cursor_shape(Input.CURSOR_CROSS)
		return
	if htype.is_empty() or hid < 0:
		_apply_cursor_shape(Input.CURSOR_ARROW)
		return
	# Crosshair cursor when hovering hostile target with local units selected
	if not world.selected_unit_ids.is_empty():
		if htype == "unit":
			var urec := world.get_unit_record(hid)
			var ut := int(urec.get("team", -1))
			var uk := int(urec.get("kind", -1))
			if ut >= 0 and not _is_allied_to_sel(ut, world.local_team) and ut != 6 and ut != 7 and ut != 8:
				if uk == 32 and _get_selected_suuibas().is_empty():
					pass
				elif ut != 9 or not _get_selected_combat_units().is_empty():
					_apply_cursor_shape(Input.CURSOR_CROSS)
					return
		elif htype == "building":
			var brec := world.get_building_record(hid)
			var bt := int(brec.get("team", -1))
			if bt >= 0 and not _is_allied_to_sel(bt, world.local_team) and bt != 6 and bt != 7 and bt != 8:
				var storm_d := (int(brec.get("flags", 0)) & 128) != 0
				if bt != 9 or (not _get_selected_combat_units().is_empty() and not (storm_d and not _get_selected_villagers().is_empty())):
					_apply_cursor_shape(Input.CURSOR_CROSS)
					return
		elif htype == "animal":
			var arec := world.get_animal_record(hid)
			var ak := int(arec.get("kind", 7))
			if ak == 14 or (ak >= 10 and ak <= 13):
				_apply_cursor_shape(Input.CURSOR_CROSS)
				return
	_apply_cursor_shape(Input.CURSOR_POINTING_HAND)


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
			var wp := world.find_animal_position_by_kind(14)
			if wp == Vector3(99999.0, 0.0, 0.0):
				wp = world.find_animal_position_by_kind(9)
			if wp != Vector3(99999.0, 0.0, 0.0):
				found = wp + Vector3(0.0, 0.75, 0.0)
				ok = true
		elif tgt == "amaterasu":
			var awp := world.find_animal_position_by_kind(9)
			if awp != Vector3(99999.0, 0.0, 0.0):
				found = awp + Vector3(0.0, 0.75, 0.0)
				ok = true
		elif tgt == "enterprise":
			var ents: Variant = world.latest_snapshot.get("enterprises", [])
			if ents is Array and not (ents as Array).is_empty():
				var e0: Dictionary = (ents as Array)[0] as Dictionary
				var ex := float(e0.get("x", 0.0))
				var ez := float(e0.get("z", 0.0))
				found = Vector3(ex, maxf(0.0, world.sample_terrain_height(ex, ez)), ez)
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
				world.sim_bridge.CmdMove(my_units, center.x + 14.0, center.z + 12.0, true, false)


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
		var cam_lim := _get_cam_pan_limit()
		target_focus += _pan_velocity * delta
		target_focus.x = clampf(target_focus.x, -cam_lim, cam_lim)
		target_focus.z = clampf(target_focus.z, -cam_lim, cam_lim)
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
		sobel_mat.render_priority = -10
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


func _create_blueprint_material(bp_sh: Shader, state_idx: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = bp_sh
	mat.render_priority = 12
	if state_idx == 2:
		mat.set_shader_parameter("primary_color", Color(0.98, 0.20, 0.16, 0.66))
		mat.set_shader_parameter("rim_color", Color(1.0, 0.62, 0.52, 1.0))
		mat.set_shader_parameter("is_blocked", 1.0)
	elif state_idx == 1:
		mat.set_shader_parameter("primary_color", Color(1.0, 0.82, 0.24, 0.68))
		mat.set_shader_parameter("rim_color", Color(1.0, 0.96, 0.68, 1.0))
		mat.set_shader_parameter("is_blocked", 0.0)
	else:
		mat.set_shader_parameter("primary_color", Color(0.18, 0.92, 0.58, 0.62))
		mat.set_shader_parameter("rim_color", Color(0.70, 1.0, 0.88, 1.0))
		mat.set_shader_parameter("is_blocked", 0.0)
	return mat


func _build_3d_cursors() -> void:
	# 1. AAA 3D Architectural Blueprint Projection Root (real building .tscn + Nawabari stakes + tactical range ring!)
	_build_ghost = Node3D.new()
	_build_ghost.name = "BuildBlueprintRoot"
	_build_ghost.visible = false
	add_child(_build_ghost)

	_build_blueprint_root = Node3D.new()
	_build_blueprint_root.name = "BlueprintMeshHolder"
	_build_ghost.add_child(_build_blueprint_root)

	var bp_sh := load(SHADER_BLUEPRINT) as Shader
	if bp_sh != null:
		_build_blueprint_mat = _create_blueprint_material(bp_sh, 0)
		_wall_bp_mat_valid = _create_blueprint_material(bp_sh, 0)
		_wall_bp_mat_snapped = _create_blueprint_material(bp_sh, 1)
		_wall_bp_mat_blocked = _create_blueprint_material(bp_sh, 2)

	# Nawabari Ground Footprint Frame (hovers cleanly at y=+0.26m) + 4 Corner Stakes (height=0.95m) + Entrance Chevron
	_build_footprint_frame = Node3D.new()
	_build_footprint_frame.name = "NawabariFootprintFrame"
	var frame_mat := StandardMaterial3D.new()
	frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	frame_mat.albedo_color = Color(0.18, 0.92, 0.58, 0.88)
	frame_mat.emission_enabled = true
	frame_mat.emission = Color(0.24, 0.94, 0.62)
	frame_mat.emission_energy_multiplier = 1.75
	frame_mat.render_priority = 13
	for s_idx in range(4):
		var edge := MeshInstance3D.new()
		var eb := BoxMesh.new()
		eb.size = Vector3(2.0, 0.07, 0.09) if s_idx < 2 else Vector3(0.09, 0.07, 2.0)
		edge.mesh = eb
		edge.material_override = frame_mat
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		edge.position = Vector3(0.0, 0.26, -1.0 if s_idx == 0 else 1.0) if s_idx < 2 else Vector3(-1.0 if s_idx == 2 else 1.0, 0.26, 0.0)
		_build_footprint_frame.add_child(edge)
	var stake_m := CylinderMesh.new()
	stake_m.top_radius = 0.065; stake_m.bottom_radius = 0.075; stake_m.height = 0.95; stake_m.radial_segments = 6
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var st := MeshInstance3D.new()
			st.mesh = stake_m
			st.material_override = frame_mat
			st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			st.position = Vector3(sx, 0.52, sz)
			_build_footprint_frame.add_child(st)
	# Front doorway chevron pointing along +Z
	var chev := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.01; cm.bottom_radius = 0.30; cm.height = 0.55; cm.radial_segments = 3
	chev.mesh = cm
	chev.material_override = frame_mat
	chev.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chev.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	chev.position = Vector3(0.0, 0.28, 1.32)
	_build_footprint_frame.add_child(chev)
	_build_ghost.add_child(_build_footprint_frame)

	# 2. Comic-Book Sumi-e Ability & Brush Ground Decals (replaces flat neon circles/beams!)
	var decal_sh := load(SHADER_COMIC_DECAL) as Shader
	var make_comic_decal_mat := func(mode_i: int, fill_c: Color, ink_c: Color) -> ShaderMaterial:
		var sm := ShaderMaterial.new()
		if decal_sh != null:
			sm.shader = decal_sh
		sm.set_shader_parameter("decal_mode", mode_i)
		sm.set_shader_parameter("fill_color", fill_c)
		sm.set_shader_parameter("ink_color", ink_c)
		sm.set_shader_parameter("paper_accent", Color(0.98, 0.92, 0.76, 1.0))
		sm.set_shader_parameter("intensity", 1.05)
		sm.render_priority = 5 + mode_i
		return sm

	var b_range_plane := PlaneMesh.new()
	b_range_plane.size = Vector2(2.0, 2.0)
	_build_range_ring = MeshInstance3D.new()
	_build_range_ring.name = "BuildAttackRangeRing"
	_build_range_ring.mesh = b_range_plane
	_build_range_ring_mat = make_comic_decal_mat.call(1, Color(0.95, 0.76, 0.28, 0.75), Color(0.08, 0.06, 0.05, 0.92))
	_build_range_ring.material_override = _build_range_ring_mat
	_build_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_range_ring.visible = false
	add_child(_build_range_ring)

	var aoe_plane := PlaneMesh.new()
	aoe_plane.size = Vector2(2.0, 2.0)
	_target_decal = MeshInstance3D.new()
	_target_decal.mesh = aoe_plane
	_target_decal_mat = make_comic_decal_mat.call(0, Color(0.96, 0.36, 0.24, 0.90), Color(0.06, 0.05, 0.06, 0.96))
	_target_decal.material_override = _target_decal_mat
	_target_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_decal.visible = false
	add_child(_target_decal)

	var range_plane := PlaneMesh.new()
	range_plane.size = Vector2(2.0, 2.0)
	_hero_range_ring = MeshInstance3D.new()
	_hero_range_ring.name = "HeroSkillRangeRing"
	_hero_range_ring.mesh = range_plane
	_hero_range_ring_mat = make_comic_decal_mat.call(1, Color(0.96, 0.80, 0.36, 0.72), Color(0.07, 0.06, 0.05, 0.90))
	_hero_range_ring.material_override = _hero_range_ring_mat
	_hero_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero_range_ring.visible = false
	add_child(_hero_range_ring)

	var beam_plane := PlaneMesh.new()
	beam_plane.size = Vector2(1.0, 1.0)
	_hero_line_beam = MeshInstance3D.new()
	_hero_line_beam.name = "HeroSkillLineBeam"
	_hero_line_beam.mesh = beam_plane
	_hero_line_beam_mat = make_comic_decal_mat.call(2, Color(0.98, 0.34, 0.14, 0.92), Color(0.06, 0.04, 0.04, 0.96))
	_hero_line_beam.material_override = _hero_line_beam_mat
	_hero_line_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero_line_beam.visible = false
	add_child(_hero_line_beam)

	# 3. Dynamic Converging 3D Japanese Tactical Crosshair (4 inward arrows + expanding ripple ring + vertical beacon!)
	_order_marker = Node3D.new()
	_order_marker.name = "DynamicOrderCrosshair"
	_order_marker.visible = false
	add_child(_order_marker)

	_order_marker_mat = StandardMaterial3D.new()
	_order_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_order_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_order_marker_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_order_marker_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_order_marker_mat.albedo_color = Color(0.36, 0.96, 0.68, 0.96)
	_order_marker_mat.emission_enabled = true
	_order_marker_mat.emission = Color(0.36, 0.96, 0.68)
	_order_marker_mat.emission_energy_multiplier = 2.6
	_order_marker_mat.render_priority = 15

	_order_marker_ring_mat = _order_marker_mat.duplicate() as StandardMaterial3D
	_order_marker_ring_mat.render_priority = 14

	var ring := TorusMesh.new()
	ring.inner_radius = 0.84
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 8
	_order_marker_ring = MeshInstance3D.new()
	_order_marker_ring.mesh = ring
	_order_marker_ring.material_override = _order_marker_ring_mat
	_order_marker_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_order_marker.add_child(_order_marker_ring)

	# Sharp arrow chevron triangle pointing inward toward center (0, 0, -tip)
	var chev_st := SurfaceTool.new()
	chev_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	chev_st.set_normal(Vector3.UP)
	chev_st.add_vertex(Vector3(0.0, 0.0, -0.44))
	chev_st.add_vertex(Vector3(0.24, 0.0, 0.18))
	chev_st.add_vertex(Vector3(0.0, 0.0, 0.02))
	chev_st.add_vertex(Vector3(0.0, 0.0, -0.44))
	chev_st.add_vertex(Vector3(0.0, 0.0, 0.02))
	chev_st.add_vertex(Vector3(-0.24, 0.0, 0.18))
	var chev_mesh := chev_st.commit()
	_order_marker_chevrons.clear()
	for ci in range(4):
		var cmi := MeshInstance3D.new()
		cmi.mesh = chev_mesh
		cmi.material_override = _order_marker_mat
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_order_marker.add_child(cmi)
		_order_marker_chevrons.append(cmi)

	# Crisp vertical diamond pin dropping right onto the exact clicked coordinate
	var pin_mesh := CylinderMesh.new()
	pin_mesh.top_radius = 0.14
	pin_mesh.bottom_radius = 0.015
	pin_mesh.height = 0.72
	pin_mesh.radial_segments = 4
	_order_marker_pin = MeshInstance3D.new()
	_order_marker_pin.mesh = pin_mesh
	_order_marker_pin.material_override = _order_marker_mat
	_order_marker_pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_order_marker.add_child(_order_marker_pin)


func _prepare_blueprint_instance(inst: Node3D, mat: ShaderMaterial) -> Array[MeshInstance3D]:
	# Strip BOTH CollisionObject3D AND OccluderInstance3D so the blueprint's own box occluder NEVER culls its translucent mesh!
	var st: Array[Node] = [inst]
	var rem: Array[Node] = []
	var meshes: Array[MeshInstance3D] = []
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is CollisionObject3D or cur is OccluderInstance3D:
			rem.append(cur)
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = 0.0
			mi.visibility_range_end = 0.0
			if mat != null:
				mi.material_override = mat
			meshes.append(mi)
		for c in cur.get_children():
			st.append(c)
	for rn in rem:
		if is_instance_valid(rn):
			rn.free()
	return meshes


func _ensure_blueprint_model(bldg_key: String) -> void:
	if _build_blueprint_root == null or bldg_key == _build_blueprint_active_key:
		return
	_build_blueprint_active_key = bldg_key
	for ch in _build_blueprint_root.get_children():
		(ch as Node3D).visible = false
	if bldg_key.is_empty() or world == null or world._factory == null:
		return
	if _build_blueprint_cache.has(bldg_key):
		var cached: Node3D = _build_blueprint_cache[bldg_key] as Node3D
		if cached != null and is_instance_valid(cached):
			cached.visible = true
			return
	# Resolve model_name and kind from world.buildings_meta
	var mname := "bldg_jp_house"
	var bkind := 1
	var brad := pending_build_radius
	var low := bldg_key.to_lower()
	for meta_v in world.buildings_meta:
		var m: Dictionary = meta_v
		var mk := str(m.get("key", "")).to_lower()
		var mm := str(m.get("model_name", "")).to_lower()
		if mk == low or mm == low or (low == "tc" and mk == "town_center") or (low == "tower" and mk == "watch_tower"):
			mname = str(m.get("model_name", mname))
			bkind = int(m.get("kind", bkind))
			brad = maxf(1.2, float(m.get("radius", brad)))
			break
	var inst: Node3D = world._factory.instantiate_building(mname, bkind, Color(0.24, 0.92, 0.65), brad)
	if inst != null:
		_prepare_blueprint_instance(inst, _build_blueprint_mat)
		_build_blueprint_root.add_child(inst)
		_build_blueprint_cache[bldg_key] = inst


func _get_building_meta_by_key(bldg_key: String) -> Dictionary:
	if world == null:
		return {}
	var low := bldg_key.to_lower()
	for meta_v in world.buildings_meta:
		var m: Dictionary = meta_v
		var mk := str(m.get("key", "")).to_lower()
		if mk == low or (low == "tc" and mk == "town_center") or (low == "tower" and mk == "watch_tower"):
			return m
	return {}


func _validate_build_spot(pos: Vector3, bldg_key: String) -> Dictionary:
	if world != null and world.sim_bridge != null and world.sim_bridge.has_method("CheckCanPlaceBuilding"):
		var t_use: int = pending_sandbox_team if pending_sandbox_build else world.local_team
		var res: Variant = world.sim_bridge.call("CheckCanPlaceBuilding", t_use, bldg_key, pos.x, pos.z, pending_sandbox_build)
		if res is Dictionary:
			return res as Dictionary
	var ok := pos.y > 0.12 and absf(pos.x) < world.world_size * 0.46 and absf(pos.z) < world.world_size * 0.46
	return { "ok": ok, "reason": "" if ok else "Недопустимое место" }


func _place_single_building(build_hit: Vector3, build_rot: float, queued: bool, was_snapped: bool) -> void:
	if pending_sandbox_build:
		if world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdSandboxPlaceBuilding"):
			world.sim_bridge.CmdSandboxPlaceBuilding(pending_build_key, build_hit.x, build_hit.z, pending_sandbox_team, build_rot)
			_spawn_order_marker(build_hit, Color(1.0, 0.86, 0.30) if was_snapped else Color(0.32, 0.96, 0.56))
			_play_ui_sound("ui_click")
	else:
		var builders := _get_selected_villagers()
		if not builders.is_empty():
			_cmd_build(builders, pending_build_key, build_hit.x, build_hit.z, build_rot, queued)
			_spawn_order_marker(build_hit, Color(1.0, 0.86, 0.30) if was_snapped else Color(0.32, 0.96, 0.56))
			_play_selected_unit_order_sound()


func _hide_wall_drag_ghosts() -> void:
	for gm in _wall_drag_ghosts:
		if is_instance_valid(gm):
			gm.visible = false


func _get_disc_grid_topology(grid_n: int) -> Dictionary:
	if _disc_topology_cache.has(grid_n):
		return _disc_topology_cache[grid_n] as Dictionary
	var stride := grid_n + 1
	var vcount := stride * stride
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	normals.resize(vcount)
	uvs.resize(vcount)
	var inv_n := 1.0 / float(grid_n)
	for iz in range(stride):
		var v := float(iz) * inv_n
		for ix in range(stride):
			var idx := iz * stride + ix
			normals[idx] = Vector3.UP
			uvs[idx] = Vector2(float(ix) * inv_n, v)
	var indices := PackedInt32Array()
	indices.resize(grid_n * grid_n * 6)
	var ptr := 0
	for iz in range(grid_n):
		for ix in range(grid_n):
			var i00 := iz * stride + ix
			var i10 := i00 + 1
			var i01 := i00 + stride
			var i11 := i01 + 1
			indices[ptr] = i00; indices[ptr + 1] = i10; indices[ptr + 2] = i01
			indices[ptr + 3] = i10; indices[ptr + 4] = i11; indices[ptr + 5] = i01
			ptr += 6
	var topo := { "normals": normals, "uvs": uvs, "indices": indices }
	_disc_topology_cache[grid_n] = topo
	return topo


func _update_terrain_conforming_disc_mesh(
	mi: MeshInstance3D,
	center_xz: Vector2,
	radius: float,
	y_lift: float = 0.24,
	grid_n: int = 18
) -> void:
	if mi == null or world == null:
		return
	var safe_r := maxf(0.25, radius)
	var last_c: Vector2 = mi.get_meta("_tdisc_center", Vector2(99999.0, 99999.0)) as Vector2
	var last_r: float = float(mi.get_meta("_tdisc_radius", -1.0))
	var last_l: float = float(mi.get_meta("_tdisc_lift", -1.0))
	var last_n: int = int(mi.get_meta("_tdisc_n", -1))
	if last_n == grid_n and last_c.distance_squared_to(center_xz) < 0.0004 and absf(last_r - safe_r) < 0.005 and absf(last_l - y_lift) < 0.004:
		return

	mi.set_meta("_tdisc_center", center_xz)
	mi.set_meta("_tdisc_radius", safe_r)
	mi.set_meta("_tdisc_lift", y_lift)
	mi.set_meta("_tdisc_n", grid_n)

	var topo := _get_disc_grid_topology(grid_n)
	var stride := grid_n + 1
	var vcount := stride * stride
	var verts: PackedVector3Array = mi.get_meta("_tdisc_verts", PackedVector3Array()) as PackedVector3Array
	if verts.size() != vcount:
		verts.resize(vcount)
		mi.set_meta("_tdisc_verts", verts)

	var inv_n := 1.0 / float(grid_n)
	for iz in range(stride):
		var v_norm := float(iz) * inv_n * 2.0 - 1.0
		var dz := v_norm * safe_r
		var wz := center_xz.y + dz
		for ix in range(stride):
			var u_norm := float(ix) * inv_n * 2.0 - 1.0
			var dx := u_norm * safe_r
			var wx := center_xz.x + dx
			var wy := maxf(0.14, world.sample_terrain_height(wx, wz)) + y_lift
			verts[iz * stride + ix] = Vector3(dx, wy, dz)

	var amesh: ArrayMesh = mi.mesh as ArrayMesh
	if amesh == null:
		amesh = ArrayMesh.new()
		mi.mesh = amesh
	else:
		amesh.clear_surfaces()

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = topo["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = topo["uvs"]
	arrays[Mesh.ARRAY_INDEX] = topo["indices"]
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	mi.position = Vector3(center_xz.x, 0.0, center_xz.y)
	mi.rotation = Vector3.ZERO
	mi.scale = Vector3.ONE


func _update_terrain_conforming_beam_mesh(
	mi: MeshInstance3D,
	start_xz: Vector2,
	dir_xz: Vector2,
	width: float,
	length: float,
	y_lift: float = 0.24,
	segs_w: int = 4,
	segs_l: int = 16
) -> void:
	if mi == null or world == null:
		return
	var safe_w := maxf(0.4, width)
	var safe_l := maxf(0.5, length)
	var fwd := dir_xz.normalized() if dir_xz.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var right := Vector2(fwd.y, -fwd.x)

	var stride_w := segs_w + 1
	var stride_l := segs_l + 1
	var vcount := stride_w * stride_l
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(vcount)
	normals.resize(vcount)
	uvs.resize(vcount)

	var half_w := safe_w * 0.5
	for il in range(stride_l):
		var v := float(il) / float(segs_l)
		var dist_along := v * safe_l
		for iw in range(stride_w):
			var u := float(iw) / float(segs_w)
			var lat := (u * 2.0 - 1.0) * half_w
			var off := fwd * dist_along + right * lat
			var wx := start_xz.x + off.x
			var wz := start_xz.y + off.y
			var wy := maxf(0.14, world.sample_terrain_height(wx, wz)) + y_lift
			var idx := il * stride_w + iw
			verts[idx] = Vector3(off.x, wy, off.y)
			normals[idx] = Vector3.UP
			uvs[idx] = Vector2(u, v)

	var indices := PackedInt32Array()
	indices.resize(segs_w * segs_l * 6)
	var ptr := 0
	for il in range(segs_l):
		for iw in range(segs_w):
			var i00 := il * stride_w + iw
			var i10 := i00 + 1
			var i01 := i00 + stride_w
			var i11 := i01 + 1
			indices[ptr] = i00; indices[ptr + 1] = i10; indices[ptr + 2] = i01
			indices[ptr + 3] = i10; indices[ptr + 4] = i11; indices[ptr + 5] = i01
			ptr += 6

	var amesh: ArrayMesh = mi.mesh as ArrayMesh
	if amesh == null:
		amesh = ArrayMesh.new()
		mi.mesh = amesh
	else:
		amesh.clear_surfaces()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	mi.position = Vector3(start_xz.x, 0.0, start_xz.y)
	mi.rotation = Vector3.ZERO
	mi.scale = Vector3.ONE


func _spawn_wall_drag_blueprint() -> Node3D:
	var inst: Node3D = null
	if world != null and world._factory != null:
		inst = world._factory.instantiate_building("bldg_jp_wall", 13, Color(0.24, 0.92, 0.65), 1.4)
	if inst == null:
		inst = Node3D.new()
		var fb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(8.50, 3.60, 1.88)
		fb.mesh = bm
		fb.position = Vector3(0.0, 1.80, 0.0)
		inst.add_child(fb)
	var meshes := _prepare_blueprint_instance(inst, _wall_bp_mat_valid)
	inst.set_meta("_bp_meshes", meshes)
	inst.set_meta("_bp_mat_state", 0)
	add_child(inst)
	return inst


func _update_wall_drag_preview(end_hit: Vector3) -> void:
	# Exact measured world span of bldg_jp_wall (8.50m x 1.89m along local +X, 0.26m tight masonry overlap)
	const WALL_SPAN := 8.24
	var delta_xz := Vector2(end_hit.x - _wall_drag_start.x, end_hit.z - _wall_drag_start.z)
	var dist_xz := delta_xz.length()
	var count := clampi(int(floor(dist_xz / WALL_SPAN)) + 1, 1, 16)
	var wall_rot := pending_build_rot
	if dist_xz > 0.35:
		# Snap drag line cleanly to 45-deg Sengoku fortification angles with local +X aligned END-TO-END along drag!
		var raw_ang := atan2(-delta_xz.y, delta_xz.x)
		wall_rot = roundf(raw_ang / (PI * 0.25)) * (PI * 0.25)
	var sdir := Vector2(cos(wall_rot), -sin(wall_rot))
	_wall_drag_segments.clear()
	for idx in range(count):
		var px := _wall_drag_start.x + sdir.x * (float(idx) * WALL_SPAN)
		var pz := _wall_drag_start.z + sdir.y * (float(idx) * WALL_SPAN)
		var py := world.sample_terrain_height(px, pz)
		var p := Vector3(px, py, pz)
		var chk := _validate_build_spot(p, pending_build_key)
		var is_valid: bool = bool(chk.get("ok", false))
		_wall_drag_segments.append({ "pos": p, "rot": wall_rot, "valid": is_valid })
		while _wall_drag_ghosts.size() <= idx:
			_wall_drag_ghosts.append(_spawn_wall_drag_blueprint())
		var gm := _wall_drag_ghosts[idx]
		gm.visible = true
		gm.position = p
		gm.rotation.y = wall_rot
		var seg_state := 2 if not is_valid else (1 if (_wall_drag_snapped_start or idx > 0) else 0)
		if int(gm.get_meta("_bp_mat_state", -1)) != seg_state:
			gm.set_meta("_bp_mat_state", seg_state)
			var use_mat: ShaderMaterial = _wall_bp_mat_blocked if seg_state == 2 else (_wall_bp_mat_snapped if seg_state == 1 else _wall_bp_mat_valid)
			var mesh_arr: Variant = gm.get_meta("_bp_meshes", [])
			if mesh_arr is Array:
				for mv in (mesh_arr as Array):
					if mv is MeshInstance3D and is_instance_valid(mv):
						(mv as MeshInstance3D).material_override = use_mat
	for hi in range(count, _wall_drag_ghosts.size()):
		if is_instance_valid(_wall_drag_ghosts[hi]):
			_wall_drag_ghosts[hi].visible = false


func _update_3d_cursors(delta: float) -> void:
	_skill_pulse_t += delta
	var mp := get_viewport().get_mouse_position()
	_last_ground_hit = _raycast_ground(mp)

	if input_mode == InputMode.BUILD:
		_ensure_blueprint_model(pending_build_key)
		_build_ghost.visible = true
		_target_decal.visible = false
		_hero_range_ring.visible = false
		_hero_line_beam.visible = false
		var ghost_pos := _last_ground_hit
		var snapped := false
		var shift_snapped := false
		var low_k := pending_build_key.to_lower()
		var is_wall_key := low_k.contains("wall")
		var is_gate_key := low_k.contains("gate")
		var is_wall_or_gate := is_wall_key or is_gate_key
		var shift_held := Input.is_key_pressed(KEY_SHIFT)
		if shift_held:
			var snap_info := _compute_shift_building_snap(_last_ground_hit, pending_build_key)
			if bool(snap_info["snapped"]):
				ghost_pos = snap_info["pos"] as Vector3
				var anchor_id: int = int(snap_info.get("anchor_id", -1))
				if anchor_id != _last_shift_snap_bid:
					pending_build_rot = float(snap_info["rot"])
					_last_shift_snap_bid = anchor_id
				snapped = true
				shift_snapped = true
			else:
				_last_shift_snap_bid = -1
		else:
			_last_shift_snap_bid = -1
			if is_wall_or_gate:
				var snap_info := _compute_magnetic_build_snap(_last_ground_hit)
				if bool(snap_info["snapped"]):
					ghost_pos = snap_info["pos"] as Vector3
					pending_build_rot = float(snap_info["rot"])
					snapped = true
		if _wall_drag_active:
			_update_wall_drag_preview(ghost_pos)
			_build_ghost.visible = false
		else:
			_hide_wall_drag_ghosts()
		_ghost_rot_visual = lerp_angle(_ghost_rot_visual, pending_build_rot, 1.0 - exp(-18.0 * delta))
		_build_ghost.position = ghost_pos
		_build_ghost.rotation.y = _ghost_rot_visual
		if _build_footprint_frame != null:
			if is_wall_key:
				_build_footprint_frame.scale = Vector3(1.52, 1.0, 0.72)
			elif is_gate_key:
				_build_footprint_frame.scale = Vector3(2.05, 1.0, 1.15)
			else:
				var fsc := maxf(1.2, pending_build_radius * 0.96)
				_build_footprint_frame.scale = Vector3(fsc, 1.0, fsc)
		var check := _validate_build_spot(ghost_pos, pending_build_key)
		_last_build_valid = bool(check.get("ok", false))
		_last_build_reason = str(check.get("reason", ""))
		var b_state := 2 if (not _last_build_valid) else (1 if snapped else 0)
		var tgt_prim := Color(0.98, 0.20, 0.16, 0.66) if b_state == 2 else (Color(1.0, 0.82, 0.24, 0.68) if b_state == 1 else Color(0.18, 0.92, 0.58, 0.62))
		var tgt_rim := Color(1.0, 0.62, 0.52, 1.0) if b_state == 2 else (Color(1.0, 0.96, 0.68, 1.0) if b_state == 1 else Color(0.70, 1.0, 0.88, 1.0))
		var tgt_blk := 1.0 if b_state == 2 else 0.0
		var bp_alpha := 1.0 - exp(-16.0 * delta)
		_bp_cur_primary = _bp_cur_primary.lerp(tgt_prim, bp_alpha)
		_bp_cur_rim = _bp_cur_rim.lerp(tgt_rim, bp_alpha)
		_bp_cur_blocked = lerpf(_bp_cur_blocked, tgt_blk, bp_alpha)
		if _build_blueprint_mat != null:
			_build_blueprint_mat.set_shader_parameter("primary_color", _bp_cur_primary)
			_build_blueprint_mat.set_shader_parameter("rim_color", _bp_cur_rim)
			_build_blueprint_mat.set_shader_parameter("is_blocked", _bp_cur_blocked)
		var frame_col := Color(0.98, 0.22, 0.18, 0.94) if b_state == 2 else (Color(1.0, 0.84, 0.26, 0.94) if b_state == 1 else Color(0.18, 0.92, 0.58, 0.90))
		if _build_footprint_frame != null and _build_footprint_frame.get_child_count() > 0:
			var fm := (_build_footprint_frame.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
			if fm != null:
				fm.albedo_color = frame_col
				fm.emission = frame_col
		# Show terrain-conforming tactical attack-range ring when placing WatchTower, Castle or TownCenter!
		var bmeta := _get_building_meta_by_key(pending_build_key)
		var atk_range := float(bmeta.get("attack_range", 0.0))
		if atk_range > 1.5 and _build_range_ring != null:
			_build_range_ring.visible = true
			_update_terrain_conforming_disc_mesh(_build_range_ring, Vector2(ghost_pos.x, ghost_pos.z), atk_range, 0.24, 18)
			_build_range_ring_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
			_build_range_ring_mat.set_shader_parameter("uv_rotation", 0.0)
			_build_range_ring_mat.set_shader_parameter("aspect_override", 0.0)
		elif _build_range_ring != null:
			_build_range_ring.visible = false
		var cost_parts: PackedStringArray = []
		for ck in [["wood", "Д"], ["food", "Р"], ["gold", "З"], ["stone", "К"]]:
			var cv := int(bmeta.get(ck[0], 0))
			if cv > 0:
				cost_parts.append("%d %s" % [cv, ck[1]])
		var hint_r := _last_build_reason
		if hint_r.is_empty():
			if _wall_drag_active:
				hint_r = "Линия стен: %d сегм. · Отпустите ЛКМ" % _wall_drag_segments.size()
			elif shift_snapped:
				hint_r = "Привязка к зданию [Shift] · [R] поворот"
			elif snapped:
				hint_r = "Магнитная стыковка · [R] поворот"
			else:
				hint_r = "[R] поворот · [Shift] привязка к зданию / очередь"
		build_preview_changed.emit(_last_build_valid, hint_r, " · ".join(cost_parts), mp)
	elif input_mode == InputMode.BRUSH:
		_build_ghost.visible = false
		if _build_range_ring != null:
			_build_range_ring.visible = false
		_hero_range_ring.visible = false
		_hero_line_beam.visible = false
		_target_decal.visible = true
		var rad := pending_brush_radius
		_update_terrain_conforming_disc_mesh(_target_decal, Vector2(_last_ground_hit.x, _last_ground_hit.z), rad, 0.24, 18)
		var col := Color(0.98, 0.56, 0.76, 0.90)
		if pending_brush_key == "thunder":
			col = Color(0.45, 0.84, 1.0, 0.92)
		elif pending_brush_key == "gale":
			col = Color(0.24, 0.92, 0.78, 0.92)
		elif pending_brush_key == "sunrise":
			col = Color(1.0, 0.74, 0.22, 0.95)
		_target_decal_mat.set_shader_parameter("decal_mode", 0)
		_target_decal_mat.set_shader_parameter("fill_color", col)
		_target_decal_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
		_target_decal_mat.set_shader_parameter("uv_rotation", _skill_pulse_t * 0.35)
		_target_decal_mat.set_shader_parameter("aspect_override", 0.0)
	elif input_mode == InputMode.HERO_SKILL:
		_build_ghost.visible = false
		if _build_range_ring != null:
			_build_range_ring.visible = false
		var hrec := world.get_unit_record(pending_hero_id)
		if hrec.is_empty():
			cancel_mode()
			return
		var hnode: Node3D = hrec.get("node", null)
		var hpos: Vector3 = hnode.position if (hnode != null and is_instance_valid(hnode)) else (hrec.get("target_pos", Vector3.ZERO) as Vector3)
		var stype: String = str(pending_skill_spec.get("type", "circle"))
		var cast_range: float = float(pending_skill_spec.get("range", 12.0))
		var scol: Color = pending_skill_spec.get("color", Color(1.0, 0.78, 0.24, 0.90)) as Color
		var pulse := 0.95 + 0.05 * sin(_skill_pulse_t * 6.0)

		if cast_range > 0.5:
			_hero_range_ring.visible = true
			_update_terrain_conforming_disc_mesh(_hero_range_ring, Vector2(hpos.x, hpos.z), cast_range, 0.22, 18)
			_hero_range_ring_mat.set_shader_parameter("decal_mode", 1)
			_hero_range_ring_mat.set_shader_parameter("fill_color", Color(scol.r, scol.g, scol.b, 0.68))
			_hero_range_ring_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
			_hero_range_ring_mat.set_shader_parameter("uv_rotation", _skill_pulse_t * 0.18)
			_hero_range_ring_mat.set_shader_parameter("aspect_override", 0.0)
		else:
			_hero_range_ring.visible = false

		if stype == "line":
			var raw_delta := Vector2(_last_ground_hit.x - hpos.x, _last_ground_hit.z - hpos.z)
			var raw_dist := raw_delta.length()
			var dir2 := raw_delta / raw_dist if raw_dist > 0.05 else (Vector2(sin(hnode.rotation.y), cos(hnode.rotation.y)) if (hnode != null and is_instance_valid(hnode)) else Vector2(0.0, 1.0))
			var beam_len := clampf(raw_dist, 1.8, cast_range) if bool(pending_skill_spec.get("clamp_to_cursor", false)) else cast_range
			var beam_w: float = float(pending_skill_spec.get("width", 2.8)) * pulse
			_hero_line_beam.visible = true
			_update_terrain_conforming_beam_mesh(_hero_line_beam, Vector2(hpos.x, hpos.z), dir2, beam_w, beam_len, 0.25, 4, 16)
			_hero_line_beam_mat.set_shader_parameter("decal_mode", 2)
			_hero_line_beam_mat.set_shader_parameter("fill_color", Color(scol.r, scol.g, scol.b, 0.92))
			_hero_line_beam_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
			_hero_line_beam_mat.set_shader_parameter("uv_rotation", 0.0)
			_hero_line_beam_mat.set_shader_parameter("aspect_override", beam_len / maxf(0.25, beam_w))

			var end_rad: float = float(pending_skill_spec.get("end_radius", 0.0))
			if end_rad > 0.2:
				var tip_x := hpos.x + dir2.x * beam_len
				var tip_z := hpos.z + dir2.y * beam_len
				_target_decal.visible = true
				_update_terrain_conforming_disc_mesh(_target_decal, Vector2(tip_x, tip_z), end_rad * pulse, 0.26, 18)
				_target_decal_mat.set_shader_parameter("decal_mode", 0)
				_target_decal_mat.set_shader_parameter("fill_color", Color(scol.r, scol.g, scol.b, 0.92))
				_target_decal_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
				_target_decal_mat.set_shader_parameter("uv_rotation", -_skill_pulse_t * 0.70)
				_target_decal_mat.set_shader_parameter("aspect_override", 0.0)
			else:
				_target_decal.visible = false
		elif stype == "circle":
			_hero_line_beam.visible = false
			var aim2 := Vector2(_last_ground_hit.x - hpos.x, _last_ground_hit.z - hpos.z)
			if cast_range > 0.1 and aim2.length() > cast_range:
				aim2 = aim2.normalized() * cast_range
			var cx := hpos.x + aim2.x
			var cz := hpos.z + aim2.y
			var aoe_r: float = float(pending_skill_spec.get("radius", 4.5))
			_target_decal.visible = true
			_update_terrain_conforming_disc_mesh(_target_decal, Vector2(cx, cz), aoe_r * pulse, 0.24, 18)
			_target_decal_mat.set_shader_parameter("decal_mode", 0)
			_target_decal_mat.set_shader_parameter("fill_color", Color(scol.r, scol.g, scol.b, 0.92))
			_target_decal_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
			_target_decal_mat.set_shader_parameter("uv_rotation", _skill_pulse_t * 0.55)
			_target_decal_mat.set_shader_parameter("aspect_override", 0.0)
		elif stype == "unit":
			_hero_line_beam.visible = false
			var tid := _find_devour_enemy_unit(mp, _last_ground_hit, hpos, cast_range)
			_target_decal_mat.set_shader_parameter("decal_mode", 3)
			_target_decal_mat.set_shader_parameter("pulse_time", _skill_pulse_t)
			_target_decal_mat.set_shader_parameter("aspect_override", 0.0)
			if tid >= 0:
				var trec := world.get_unit_record(tid)
				var tpos: Vector3 = trec.get("target_pos", _last_ground_hit)
				var tnode: Node3D = trec.get("node", null)
				if tnode != null and is_instance_valid(tnode):
					tpos = tnode.position
				var trad := maxf(1.25, float(trec.get("radius", 0.7)) * 1.95) * pulse
				_target_decal.visible = true
				_update_terrain_conforming_disc_mesh(_target_decal, Vector2(tpos.x, tpos.z), trad, 0.24, 10)
				_target_decal_mat.set_shader_parameter("uv_rotation", _skill_pulse_t * 1.4)
				_target_decal_mat.set_shader_parameter("fill_color", Color(1.0, 0.16, 0.22, 0.96))
			else:
				_target_decal.visible = true
				_update_terrain_conforming_disc_mesh(_target_decal, Vector2(_last_ground_hit.x, _last_ground_hit.z), 1.15, 0.24, 10)
				_target_decal_mat.set_shader_parameter("uv_rotation", 0.0)
				_target_decal_mat.set_shader_parameter("fill_color", Color(scol.r, scol.g, scol.b, 0.48))
	else:
		_build_ghost.visible = false
		if _build_range_ring != null:
			_build_range_ring.visible = false
		_target_decal.visible = false
		_hero_range_ring.visible = false
		_hero_line_beam.visible = false


func _spawn_order_marker(pos: Vector3, col: Color) -> void:
	if _order_marker == null:
		return
	var gy := world.sample_terrain_height(pos.x, pos.z) if world != null else pos.y
	_order_marker.position = Vector3(pos.x, maxf(pos.y, gy) + 0.22, pos.z)
	_order_marker.scale = Vector3.ONE
	if _order_marker_mat != null:
		_order_marker_mat.albedo_color = Color(col.r, col.g, col.b, 0.96)
		_order_marker_mat.emission = col
	if _order_marker_ring_mat != null:
		_order_marker_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.86)
		_order_marker_ring_mat.emission = col
	_order_marker.visible = true
	_order_marker_life = ORDER_MARKER_DURATION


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
	var is_sandbox := _is_training_sandbox()
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var ut := int(rec.get("team", -1))
		if int(rec.get("kind", -1)) == 0 and (ut == world.local_team or (is_sandbox and ut >= 0 and ut <= 5)):
			out.append(uid)
	return out


func _get_selected_suuibas() -> PackedInt32Array:
	var out := PackedInt32Array()
	var is_sandbox := _is_training_sandbox()
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var ut := int(rec.get("team", -1))
		if int(rec.get("kind", -1)) == 21 and (ut == world.local_team or (is_sandbox and ut >= 0 and ut <= 5)):
			out.append(uid)
	return out


func _get_selected_ram_carts() -> PackedInt32Array:
	var out := PackedInt32Array()
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		if int(rec.get("kind", -1)) == 32:
			out.append(uid)
	return out


func _get_selected_combat_units() -> PackedInt32Array:
	var out := PackedInt32Array()
	var is_sandbox := _is_training_sandbox()
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var ut := int(rec.get("team", -1))
		var k := int(rec.get("kind", -1))
		if k > 0 and k != 29 and (ut == world.local_team or (is_sandbox and ut >= 0 and ut <= 5)):
			out.append(uid)
	return out


func _has_selected_hero() -> bool:
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var k: int = int(rec.get("kind", -1))
		if k == 15 or k == 16 or k == 17 or k == 30 or k == 31:
			return true
	return false


func _try_trigger_selected_hero_skill(slot: int) -> bool:
	var is_sandbox := _is_training_sandbox()
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		var k: int = int(rec.get("kind", -1))
		var ut := int(rec.get("team", -1))
		if (k == 15 or k == 16 or k == 17 or k == 30 or k == 31) and (ut == world.local_team or (is_sandbox and ut >= 0 and ut <= 5)):
			start_hero_skill(uid, slot)
			return true
	return false


func _play_ui_sound(cue: String) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play(cue, -5.0, 0.04, 60)


func _get_lead_selected_unit_kind() -> int:
	if world == null or world.selected_unit_ids.is_empty():
		return -1
	var rec := world.get_unit_record(world.selected_unit_ids[0])
	if rec.is_empty():
		return -1
	return int(rec.get("kind", -1))


func _play_selected_unit_select_sound() -> void:
	var kind: int = _get_lead_selected_unit_kind()
	var sm := get_node_or_null("/root/SoundManager")
	if kind >= 0 and sm != null and sm.has_method("play_unit_select"):
		sm.call("play_unit_select", kind)
		return
	_play_ui_sound("ui_click")


func _play_selected_unit_order_sound() -> void:
	var kind: int = _get_lead_selected_unit_kind()
	if kind < 0:
		return
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play_unit_order"):
		sm.call("play_unit_order", kind)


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

	# Exact measured world extents: bldg_jp_wall = 8.50m x 1.89m (half 4.25 x 0.94), bldg_jp_gate = 5.46m x 2.92m (half 2.73)
	const WALL_SPAN := 8.24         # Wall <-> Wall end-to-end flush (0.26m tight stone overlap, zero gaps, zero double-overlap)
	const WALL_GATE_STEP := 6.70    # Wall <-> Gate end-to-end flush (4.25 + 2.73 - 0.28)
	const GATE_GATE_STEP := 5.22    # Gate <-> Gate flush
	const CORNER_OFF := 3.31        # Flush 90-deg castle L-corner (4.25 - 0.94 = 3.31 along both long & perp axes!)
	var low_key := pending_build_key.to_lower()
	var placing_wall := low_key.contains("wall")
	var placing_gate := low_key.contains("gate")
	var is_wall_or_gate := placing_wall or placing_gate
	var hit_xz := Vector2(raw_hit.x, raw_hit.z)

	var best_cand_d2 := 3.45 * 3.45 # Comfortable magnetic pull radius around each end & corner connector
	var best_xz := hit_xz
	var best_rot := pending_build_rot
	var found_snap := false

	for rec_v in bldgs:
		var rec: Dictionary = rec_v
		var bkind: int = int(rec.get("kind", -1))
		var is_nbr_wall := (bkind == 13)
		var is_nbr_gate := (bkind == 14)
		# When placing a Wall or Gate, magnetically connect ONLY to existing Walls & Gates (never stick sideways to houses!)
		if is_wall_or_gate and not (is_nbr_wall or is_nbr_gate):
			continue
		var bpos: Vector3 = rec.get("pos", Vector3.ZERO)
		var brad: float = maxf(1.2, float(rec.get("radius", 2.5)))
		var brot: float = float(rec.get("rot", 0.0))
		var b_xz := Vector2(bpos.x, bpos.z)
		var max_pull := 13.5 if is_wall_or_gate else (brad + pending_build_radius + 3.8)
		if hit_xz.distance_to(b_xz) > max_pull:
			continue

		# Both bldg_jp_wall and bldg_jp_gate have their REAL LONG AXIS along local +X = (cos(rot), -sin(rot))
		# and their perpendicular/passage axis along local +Z = (sin(rot), cos(rot))!
		var long_axis := Vector2(cos(brot), -sin(brot))
		var perp_axis := Vector2(sin(brot), cos(brot))
		var end_step := WALL_SPAN
		if placing_wall and is_nbr_wall:
			end_step = WALL_SPAN
		elif (placing_wall and is_nbr_gate) or (placing_gate and is_nbr_wall):
			end_step = WALL_GATE_STEP
		elif placing_gate and is_nbr_gate:
			end_step = GATE_GATE_STEP
		else:
			end_step = maxf(WALL_SPAN, brad + pending_build_radius + 0.05)

		# Exact end-to-end straight connectors (same rotation) + 4 flush 90-deg L-corner turns at BOTH ends of the wall!
		var candidates: Array = [
			[b_xz + long_axis * end_step, brot],
			[b_xz - long_axis * end_step, brot],
		]
		if placing_wall and is_nbr_wall:
			var corner_rot := fposmod(brot + PI * 0.5, TAU)
			candidates.append([b_xz + long_axis * CORNER_OFF + perp_axis * CORNER_OFF, corner_rot])
			candidates.append([b_xz + long_axis * CORNER_OFF - perp_axis * CORNER_OFF, corner_rot])
			candidates.append([b_xz - long_axis * CORNER_OFF + perp_axis * CORNER_OFF, corner_rot])
			candidates.append([b_xz - long_axis * CORNER_OFF - perp_axis * CORNER_OFF, corner_rot])

		for cand in candidates:
			var cand_xz: Vector2 = cand[0] as Vector2
			var cand_rot: float = float(cand[1])
			var cd2 := hit_xz.distance_squared_to(cand_xz)
			if cd2 >= best_cand_d2:
				continue
			# Reject candidate slots already occupied by another existing building
			var blocked := false
			for other_v in bldgs:
				var orec: Dictionary = other_v
				var opos: Vector3 = orec.get("pos", Vector3.ZERO)
				var okind: int = int(orec.get("kind", -1))
				var orad: float = maxf(1.0, float(orec.get("radius", 2.5)))
				var min_sep := 3.65 if (is_wall_or_gate and (okind == 13 or okind == 14)) else (orad + pending_build_radius - 0.12)
				if cand_xz.distance_squared_to(Vector2(opos.x, opos.z)) < min_sep * min_sep:
					blocked = true
					break
			if blocked:
				continue
			best_cand_d2 = cd2
			best_xz = cand_xz
			best_rot = cand_rot
			found_snap = true

	if found_snap:
		var sy := world.sample_terrain_height(best_xz.x, best_xz.y)
		result["pos"] = Vector3(best_xz.x, sy, best_xz.y)
		result["rot"] = best_rot
		result["snapped"] = true
	return result


func _compute_shift_building_snap(raw_hit: Vector3, bldg_key: String) -> Dictionary:
	var result := { "pos": raw_hit, "rot": pending_build_rot, "snapped": false, "anchor_id": -1 }
	if world == null:
		return result
	var low_key := bldg_key.to_lower()
	var placing_wall := low_key.contains("wall")
	var placing_gate := low_key.contains("gate")

	# For Walls/Gates, keep exact Wall-to-Wall end-to-end magnetic snapping as first priority!
	if placing_wall or placing_gate:
		var wg_snap := _compute_magnetic_build_snap(raw_hit)
		if bool(wg_snap["snapped"]):
			wg_snap["anchor_id"] = -2
			return wg_snap

	var all_bldgs: Dictionary = world.get_all_building_records()
	if all_bldgs.is_empty():
		return result

	var hit_xz := Vector2(raw_hit.x, raw_hit.z)
	var best_bid: int = -1
	var best_rec: Dictionary = {}
	var best_edge_d: float = 8.5 # Generous magnetic pull radius from any nearby building's outer edge
	for bid_v in all_bldgs.keys():
		var rec: Dictionary = all_bldgs[bid_v]
		if float(rec.get("hp", 1.0)) <= 0.0:
			continue
		var bpos: Vector3 = rec.get("pos", Vector3.ZERO)
		var brad: float = maxf(1.2, float(rec.get("radius", 2.4)))
		var edge_d: float = hit_xz.distance_to(Vector2(bpos.x, bpos.z)) - brad
		if edge_d < best_edge_d:
			best_edge_d = edge_d
			best_bid = int(bid_v)
			best_rec = rec

	if best_bid < 0 or best_rec.is_empty():
		return result

	var apos: Vector3 = best_rec.get("pos", Vector3.ZERO)
	var a_xz := Vector2(apos.x, apos.z)
	var a_rad: float = maxf(1.2, float(best_rec.get("radius", 2.4)))
	var a_rot: float = float(best_rec.get("rot", 0.0))
	var new_rad: float = maxf(1.1, pending_build_radius)

	# Compute exact snug flush attachment distance matching C# CanPlaceBuilding (rad + b.Radius * 0.85) + crisp margin!
	var min_sim_d := new_rad + a_rad * 0.85
	var base_touch := maxf(min_sim_d + 0.14, (new_rad + a_rad) * 0.94 + 0.06)
	var ax_x := Vector2(cos(a_rot), -sin(a_rot))
	var ax_z := Vector2(sin(a_rot), cos(a_rot))

	# 4 orthogonal flush faces aligned to anchor's architecture (+ 4 diagonal corner slots as fallback!)
	var dir_specs: Array = [
		{ "dir": ax_x,  "pen": 0.0,  "rot": a_rot },
		{ "dir": -ax_x, "pen": 0.0,  "rot": a_rot },
		{ "dir": ax_z,  "pen": 0.0,  "rot": a_rot },
		{ "dir": -ax_z, "pen": 0.0,  "rot": a_rot },
		{ "dir": (ax_x + ax_z).normalized(),  "pen": 0.75, "rot": a_rot },
		{ "dir": (ax_x - ax_z).normalized(),  "pen": 0.75, "rot": a_rot },
		{ "dir": (-ax_x + ax_z).normalized(), "pen": 0.75, "rot": a_rot },
		{ "dir": (-ax_x - ax_z).normalized(), "pen": 0.75, "rot": a_rot },
	]

	var scored: Array[Dictionary] = []
	for ds in dir_specs:
		var dvec: Vector2 = ds["dir"] as Vector2
		var cand_xz := a_xz + dvec * base_touch
		var score := hit_xz.distance_to(cand_xz) + float(ds["pen"])
		scored.append({ "dir": dvec, "xz": cand_xz, "rot": float(ds["rot"]), "score": score })
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))

	# Prefer the closest strictly valid spot (trying snug flush first, then +0.26m clearance if tight)
	var fallback_xz: Vector2 = scored[0]["xz"] as Vector2
	var fallback_rot: float = float(scored[0]["rot"])
	for sc in scored:
		var dvec: Vector2 = sc["dir"] as Vector2
		for pad_v in [0.0, 0.28]:
			var pad: float = float(pad_v)
			var cxz: Vector2 = a_xz + dvec * (base_touch + pad)
			var cy := world.sample_terrain_height(cxz.x, cxz.y)
			var cpos := Vector3(cxz.x, cy, cxz.y)
			var chk := _validate_build_spot(cpos, bldg_key)
			if bool(chk.get("ok", false)):
				result["pos"] = cpos
				result["rot"] = float(sc["rot"])
				result["snapped"] = true
				result["anchor_id"] = best_bid
				return result

	# Even when invalid (e.g. steep slope or insufficient resources), still lock visually onto the closest flush face!
	var fy := world.sample_terrain_height(fallback_xz.x, fallback_xz.y)
	result["pos"] = Vector3(fallback_xz.x, fy, fallback_xz.y)
	result["rot"] = fallback_rot
	result["snapped"] = true
	result["anchor_id"] = best_bid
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


func _cmd_gather_enterprise(unit_ids: PackedInt32Array, enterprise_id: int, queued: bool = false) -> void:
	if _is_net_client():
		var args := [unit_ids, enterprise_id]
		if queued:
			args.append(true)
		_send_net_cmd("gather_enterprise", args)
	elif world.sim_bridge != null:
		_sim_call_cmd("CmdGatherEnterprise", [unit_ids, enterprise_id], queued)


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
				_sim_call_cmd("CmdMove", [args[0] as PackedInt32Array, float(args[1]), float(args[2]), bool(args[3])], bool(args[4]) if args.size() >= 5 else false)
		"dismiss_dialog":
			world.sim_bridge.CmdDismissDialog(int(args[0]) if args.size() >= 1 else -1)
		"accept_quest":
			if args.size() >= 1:
				world.sim_bridge.CmdAcceptQuest(int(args[0]))
		"gather_enterprise":
			if args.size() >= 2:
				_sim_call_cmd("CmdGatherEnterprise", [args[0] as PackedInt32Array, int(args[1])], bool(args[2]) if args.size() >= 3 else false)
		"cast_sunmo_gift":
			world.sim_bridge.CmdCastSunmoGift()


func dispatch_dismiss_dialog(dialog_id: int = -1) -> void:
	_dispatch_cmd("dismiss_dialog", [dialog_id])


func dispatch_accept_quest(quest_id: int) -> void:
	_dispatch_cmd("accept_quest", [quest_id])


func dispatch_gather_enterprise(unit_ids: PackedInt32Array, enterprise_id: int, queued: bool = false) -> void:
	_dispatch_cmd("gather_enterprise", [unit_ids, enterprise_id, queued])


func dispatch_sunmo_gift() -> void:
	_dispatch_cmd("cast_sunmo_gift", [])


func _cmd_cast_hero_skill(hero_id: int, slot_index: int, x: float, z: float, target_uid: int) -> void:
	_dispatch_cmd("cast_hero_skill", [hero_id, slot_index, x, z, target_uid])


# =============================================================================
# RMB Hold-Drag Tactical Formation Projection & Freehand Sumi-e Drawing
# =============================================================================

func _cancel_rmb_formation_drag() -> void:
	_rmb_dragging = false
	_rmb_drag_active = false
	_rmb_draw_pts = PackedVector3Array()
	_rmb_last_slots = {}
	_apply_cursor_shape(Input.CURSOR_ARROW)
	if world != null and world.has_method("clear_rmb_formation_preview"):
		world.clear_rmb_formation_preview(false)


func _update_rmb_formation_drag(screen_pos: Vector2) -> void:
	if world == null or world.selected_unit_ids.is_empty():
		_cancel_rmb_formation_drag()
		return
	var hit := _raycast_ground(screen_pos)
	if not _rmb_drag_active:
		if hit.distance_to(_rmb_start_world) >= 1.25:
			_rmb_drag_active = true
			_apply_cursor_shape(Input.CURSOR_CROSS)
		else:
			return
	if _rmb_draw_pts.is_empty():
		_rmb_draw_pts.append(_rmb_start_world)
	var last_pt: Vector3 = _rmb_draw_pts[_rmb_draw_pts.size() - 1]
	if last_pt.distance_to(hit) >= 0.55 and _rmb_draw_pts.size() < 140:
		_rmb_draw_pts.append(hit)
	var live_pts := PackedVector3Array(_rmb_draw_pts)
	if live_pts.size() < 2 or live_pts[live_pts.size() - 1].distance_to(hit) > 0.08:
		live_pts.append(hit)
	var slots := _compute_rmb_formation_slots(world.selected_unit_ids, live_pts)
	_rmb_last_slots = slots
	var positions: PackedVector3Array = slots["positions"]
	var facings: PackedFloat32Array = slots["facings"]
	var is_freehand: bool = bool(slots["is_freehand"])
	world.update_rmb_formation_preview(live_pts, positions, facings, is_freehand)


func _finish_rmb_drag(screen_pos: Vector2, shift_held: bool) -> void:
	var was_drag := _rmb_drag_active
	var pts := PackedVector3Array(_rmb_draw_pts)
	_rmb_dragging = false
	_rmb_drag_active = false
	_rmb_draw_pts = PackedVector3Array()
	_apply_cursor_shape(Input.CURSOR_ARROW)
	if world == null or world.selected_unit_ids.is_empty():
		_rmb_last_slots = {}
		if world != null and world.has_method("clear_rmb_formation_preview"):
			world.clear_rmb_formation_preview(false)
		return
	if not was_drag:
		_rmb_last_slots = {}
		if world.has_method("clear_rmb_formation_preview"):
			world.clear_rmb_formation_preview(false)
		_issue_context_right_click(screen_pos, shift_held)
		return

	var hit := _raycast_ground(screen_pos)
	if pts.is_empty():
		pts.append(_rmb_start_world)
	if pts[pts.size() - 1].distance_to(hit) > 0.10 and pts.size() < 142:
		pts.append(hit)
	var slots := _compute_rmb_formation_slots(world.selected_unit_ids, pts)
	_rmb_last_slots = {}
	var ordered_ids: PackedInt32Array = slots["ordered_ids"]
	var positions: PackedVector3Array = slots["positions"]
	var facings: PackedFloat32Array = slots["facings"]
	var is_freehand: bool = bool(slots["is_freehand"])
	var n := mini(ordered_ids.size(), positions.size())
	if n <= 0:
		world.clear_rmb_formation_preview(false)
		return

	var xs := PackedFloat32Array(); xs.resize(n)
	var zs := PackedFloat32Array(); zs.resize(n)
	var rots := PackedFloat32Array(); rots.resize(n)
	var sum_p := Vector3.ZERO
	for i in range(n):
		var p := positions[i]
		xs[i] = p.x
		zs[i] = p.z
		rots[i] = facings[i] if i < facings.size() else 0.0
		sum_p += p
	var centroid := sum_p / float(n)
	centroid.y = maxf(0.0, world.sample_terrain_height(centroid.x, centroid.z))

	var queued: bool = shift_held or Input.is_key_pressed(KEY_SHIFT)
	_cmd_move_formation_slots(ordered_ids, xs, zs, rots, queued)

	# Crisp gold/vermilion ground confirmation pulse + Sumi-e brush afterglow (0.62s)
	var pulse_col := Color(1.0, 0.42, 0.20) if is_freehand else Color(1.0, 0.86, 0.34)
	_spawn_order_marker(centroid, pulse_col)
	_play_selected_unit_order_sound()
	if world.has_method("fade_out_rmb_formation_preview"):
		world.fade_out_rmb_formation_preview(0.62)
	else:
		world.clear_rmb_formation_preview(false)
	if is_freehand and n >= 2 and world.has_method("notify_custom_formation_drawn"):
		world.notify_custom_formation_drawn(n)


func _get_formation_rank_tier(kind: int) -> int:
	match kind:
		1, 2, 6, 12, 14, 15, 18, 19, 20, 21, 23, 24, 26:
			return 0 # Frontline melee infantry, vanguard heroes & demons
		4, 5, 11, 13, 17, 22, 28:
			return 1 # Cavalry, shinobi & mounted heroes
		8, 16:
			return 2 # Daimyo & support command hero
		3, 7, 10:
			return 3 # Ranged yumi archers & teppo/tanegashima gunners
		_:
			return 4 # Siege ozutsu & villagers


func _sample_polyline_at(pts: PackedVector3Array, cum_len: PackedFloat32Array, s: float) -> Vector3:
	var n := pts.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1 or s <= 0.0:
		return pts[0]
	var total := cum_len[n - 1]
	if s >= total:
		return pts[n - 1]
	# Binary search exact segment so sharp corners (beaks, swept wings, V-wedges) stay 100% crisp!
	var lo := 0
	var hi := n - 2
	while lo < hi:
		var mid := (lo + hi) >> 1
		if cum_len[mid + 1] < s:
			lo = mid + 1
		else:
			hi = mid
	var seg_len := maxf(0.0001, cum_len[lo + 1] - cum_len[lo])
	var t := clampf((s - cum_len[lo]) / seg_len, 0.0, 1.0)
	return pts[lo].lerp(pts[lo + 1], t)


func _compute_rmb_formation_slots(unit_ids: PackedInt32Array, pts: PackedVector3Array) -> Dictionary:
	var count := unit_ids.size()
	var empty_res := {
		"ordered_ids": PackedInt32Array(),
		"positions": PackedVector3Array(),
		"facings": PackedFloat32Array(),
		"is_freehand": false,
	}
	if count == 0 or pts.is_empty():
		return empty_res

	# 1. Tactically sort selected units: melee/infantry/cavalry front ranks, ranged/siege/villagers back ranks
	var entries: Array[Dictionary] = []
	var army_sum := Vector3.ZERO
	var army_n := 0
	for uid in unit_ids:
		var rec := world.get_unit_record(uid)
		var uk: int = int(rec.get("kind", 0))
		var tier := _get_formation_rank_tier(uk)
		var upos: Vector3 = rec.get("target_pos", Vector3.ZERO)
		var unode: Node3D = rec.get("node", null) as Node3D
		if unode != null and is_instance_valid(unode):
			upos = unode.position
		if not rec.is_empty():
			army_sum += upos
			army_n += 1
		entries.append({ "id": uid, "tier": tier })
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a["tier"])
		var tb: int = int(b["tier"])
		if ta != tb:
			return ta < tb
		return int(a["id"]) < int(b["id"])
	)
	var ordered_ids := PackedInt32Array()
	ordered_ids.resize(count)
	for i in range(count):
		ordered_ids[i] = int(entries[i]["id"])

	var army_center: Vector3 = (army_sum / float(army_n)) if army_n > 0 else pts[0]
	var p_start: Vector3 = pts[0]
	var p_end: Vector3 = pts[pts.size() - 1]

	# 2. Measure max lateral deviation (plus loop/backtrack deviation) from straight chord (pts[0] -> pts[-1])
	var chord2 := Vector2(p_end.x - p_start.x, p_end.z - p_start.z)
	var chord_len := chord2.length()
	var max_dev := 0.0
	if chord_len < 0.25:
		for i in range(pts.size()):
			var d0 := Vector2(pts[i].x - p_start.x, pts[i].z - p_start.z).length()
			if d0 > max_dev:
				max_dev = d0
	else:
		var dir2 := chord2 / chord_len
		for i in range(pts.size()):
			var rel := Vector2(pts[i].x - p_start.x, pts[i].z - p_start.z)
			var perp := absf(rel.x * dir2.y - rel.y * dir2.x)
			var proj := rel.dot(dir2)
			var overshoot := maxf(0.0, maxf(-proj, proj - chord_len))
			var dev := maxf(perp, overshoot)
			if dev > max_dev:
				max_dev = dev

	# Compute exact polyline cumulative arc length (preserving all sharp corners verbatim!)
	var n_pts := pts.size()
	var cum_len := PackedFloat32Array()
	cum_len.resize(n_pts)
	cum_len[0] = 0.0
	for i in range(1, n_pts):
		var a := pts[i - 1]
		var b := pts[i]
		cum_len[i] = cum_len[i - 1] + Vector2(b.x - a.x, b.z - a.z).length()
	var total_len: float = cum_len[n_pts - 1]

	var is_freehand: bool = (max_dev >= 1.15) and (n_pts >= 3) and (total_len >= 1.25)
	var positions := PackedVector3Array()
	positions.resize(count)
	var facings := PackedFloat32Array()
	facings.resize(count)
	var map_lim := world.world_size * 0.485

	if not is_freehand:
		# MODE 1 — Tactical Formation Projection (Total War: Shogun 2 drag-width line & ranks!)
		var v_xz := Vector3(p_end.x - p_start.x, 0.0, p_end.z - p_start.z)
		var raw_len := v_xz.length()
		var span_w := maxf(2.2, raw_len)
		var T := (v_xz / raw_len) if raw_len > 0.001 else Vector3(1.0, 0.0, 0.0)
		var F := Vector3(-T.z, 0.0, T.x)
		var line_mid := (p_start + p_end) * 0.5
		var approach := Vector3(line_mid.x - army_center.x, 0.0, line_mid.z - army_center.z)
		if approach.length_squared() > 0.25 and F.dot(approach) < 0.0:
			F = -F
		var face_yaw := atan2(F.x, F.z)

		var col_step := 1.45
		var row_step := 1.55
		var cols := clampi(int(round(span_w / col_step)) + 1, 1, count)
		var actual_col_step := (span_w / float(cols - 1)) if (cols > 1 and raw_len >= 2.2) else col_step

		for i in range(count):
			var row: int = floori(float(i) / float(cols))
			var col := i % cols
			var row_start := row * cols
			var in_row := mini(cols, count - row_start)
			var col_off := (float(col) - float(in_row - 1) * 0.5) * actual_col_step
			var sx := clampf(line_mid.x + T.x * col_off - F.x * (float(row) * row_step), -map_lim, map_lim)
			var sz := clampf(line_mid.z + T.z * col_off - F.z * (float(row) * row_step), -map_lim, map_lim)
			var sy := maxf(0.0, world.sample_terrain_height(sx, sz))
			positions[i] = Vector3(sx, sy, sz)
			facings[i] = face_yaw
	else:
		# MODE 2 — Freehand Sumi-e Brush Drawing (Full corner fidelity for birds, wings, crescents & arrows!)
		var curve_sum := Vector3.ZERO
		for p in pts:
			curve_sum += p
		var curve_center := curve_sum / float(n_pts)
		var army_fwd := Vector3(curve_center.x - army_center.x, 0.0, curve_center.z - army_center.z)
		if army_fwd.length_squared() > 0.25:
			army_fwd = army_fwd.normalized()
		else:
			army_fwd = Vector3(0.0, 0.0, 1.0)

		var single_rank_cap := maxi(1, int(floor(total_len / 1.15)) + 1)
		var num_ranks := 1
		if count > single_rank_cap and count > 3:
			num_ranks = clampi(int(ceil(float(count) / float(single_rank_cap))), 2, 4)

		var placed := 0
		for r in range(num_ranks):
			var remaining := count - placed
			if remaining <= 0:
				break
			var rem_ranks := num_ranks - r
			var rank_n := int(ceil(float(remaining) / float(rem_ranks)))
			var back_off := float(r) * 1.45
			for k in range(rank_n):
				var frac := (float(k) / float(rank_n - 1)) if rank_n > 1 else 0.5
				var s := frac * total_len
				var p_on := _sample_polyline_at(pts, cum_len, s)
				# Local tangent window preserves crisp silhouettes while giving smooth facing normals
				var win := minf(0.65, total_len * 0.12)
				var p_prev := _sample_polyline_at(pts, cum_len, maxf(0.0, s - win))
				var p_next := _sample_polyline_at(pts, cum_len, minf(total_len, s + win))
				var tan_v := Vector3(p_next.x - p_prev.x, 0.0, p_next.z - p_prev.z)
				if tan_v.length_squared() < 0.0004:
					tan_v = Vector3(-army_fwd.z, 0.0, army_fwd.x)
				else:
					tan_v = tan_v.normalized()
				var nrm := Vector3(-tan_v.z, 0.0, tan_v.x).normalized()
				var out_v := Vector3(p_on.x - army_center.x, 0.0, p_on.z - army_center.z)
				if out_v.length_squared() > 1.0:
					if nrm.dot(out_v) < 0.0:
						nrm = -nrm
				elif nrm.dot(army_fwd) < 0.0:
					nrm = -nrm
				var sx := clampf(p_on.x - nrm.x * back_off, -map_lim, map_lim)
				var sz := clampf(p_on.z - nrm.z * back_off, -map_lim, map_lim)
				var sy := maxf(0.0, world.sample_terrain_height(sx, sz))
				positions[placed] = Vector3(sx, sy, sz)
				facings[placed] = atan2(nrm.x, nrm.z)
				placed += 1

	return {
		"ordered_ids": ordered_ids,
		"positions": positions,
		"facings": facings,
		"is_freehand": is_freehand,
	}


func _cmd_move_formation_slots(unit_ids: PackedInt32Array, xs: PackedFloat32Array, zs: PackedFloat32Array, rots: PackedFloat32Array, queued: bool = false) -> void:
	if unit_ids.is_empty():
		return
	if _is_net_client():
		_send_net_cmd("move_formation_slots", [unit_ids, xs, zs, rots, queued])
	elif world != null and world.sim_bridge != null:
		if world.sim_bridge.has_method("CmdMoveFormationSlots"):
			_sim_call_cmd("CmdMoveFormationSlots", [unit_ids, xs, zs, rots], queued)
		elif xs.size() > 0 and zs.size() > 0:
			# Safe fallback to centroid move if bridge method absent
			var cx := 0.0; var cz := 0.0
			for i in range(xs.size()):
				cx += xs[i]; cz += zs[i]
			_cmd_move(unit_ids, cx / float(xs.size()), cz / float(zs.size()), false, queued)
