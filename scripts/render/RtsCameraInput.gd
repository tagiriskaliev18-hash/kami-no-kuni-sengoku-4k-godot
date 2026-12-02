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

# 3D visual helpers
var _build_ghost: MeshInstance3D
var _build_ghost_mat: StandardMaterial3D
var _target_decal: MeshInstance3D
var _target_decal_mat: StandardMaterial3D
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
	target_focus = Vector3(base.x, base.y, base.z)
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
		elif k == KEY_1:
			if _try_trigger_selected_hero_skill(0):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_2:
			if _try_trigger_selected_hero_skill(1):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_3:
			if _try_trigger_selected_hero_skill(2):
				get_viewport().set_input_as_handled()
			return
		elif k == KEY_4:
			if _try_trigger_selected_hero_skill(3):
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

func jump_to_world(world_pos: Vector3) -> void:
	var lim := world.world_size * 0.48
	target_focus.x = clampf(world_pos.x, -lim, lim)
	target_focus.z = clampf(world_pos.z, -lim, lim)
	target_focus.y = maxf(0.0, world.sample_terrain_height(target_focus.x, target_focus.z))


func start_build_mode(bldg_key: String, footprint_radius: float) -> void:
	input_mode = InputMode.BUILD
	pending_build_key = bldg_key
	pending_build_radius = maxf(1.5, footprint_radius)
	pending_build_rot = 0.0
	mode_changed.emit("build", bldg_key)


func start_brush_mode(brush_key: String) -> void:
	input_mode = InputMode.BRUSH
	pending_brush_key = brush_key
	pending_brush_radius = 12.0 if brush_key == "bloom" else (6.0 if brush_key == "thunder" else 11.0)
	mode_changed.emit("brush", brush_key)


func start_hero_skill(hero_id: int, slot_index: int) -> void:
	var rec := world.get_unit_record(hero_id)
	if rec.is_empty():
		return
	var kind: int = int(rec.get("kind", -1))
	# Instant self-cast hero skills cast immediately on click/hotkey!
	var is_instant := false
	if kind == 15 and slot_index == 3: # Onijutsu Demon Legion
		is_instant = true
	elif kind == 16 and (slot_index == 0 or slot_index == 1 or slot_index == 3): # Dzumamoto Orbs/Aegis/Sun
		is_instant = true
	elif kind == 17 and (slot_index == 0 or slot_index == 3): # Shiro Flight/Dragon Split
		is_instant = true

	if is_instant:
		var pos: Vector3 = rec.get("target_pos", Vector3.ZERO)
		_cmd_cast_hero_skill(hero_id, slot_index, pos.x, pos.z, -1)
		_play_ui_sound("order_ack")
		cancel_mode()
		return

	input_mode = InputMode.HERO_SKILL
	pending_hero_id = hero_id
	pending_hero_slot = slot_index
	pending_skill_radius = 4.5 if (kind == 17 and slot_index == 2) else 6.0
	mode_changed.emit("hero_skill", "Slot %d" % (slot_index + 1))


func cancel_mode() -> void:
	input_mode = InputMode.NORMAL
	pending_build_key = ""
	pending_brush_key = ""
	pending_hero_id = -1
	if _build_ghost != null:
		_build_ghost.visible = false
	if _target_decal != null:
		_target_decal.visible = false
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

func _on_left_press(screen_pos: Vector2, shift: bool) -> void:
	var hit := _raycast_ground(screen_pos)
	match input_mode:
		InputMode.ATTACK_MOVE:
			if not world.selected_unit_ids.is_empty():
				_cmd_move(world.selected_unit_ids, hit.x, hit.z, true)
				_spawn_order_marker(hit, Color(1.0, 0.28, 0.22))
				_play_ui_sound("order_ack")
			cancel_mode()
			return
		InputMode.BUILD:
			if _last_build_valid and not pending_build_key.is_empty():
				var builders := _get_selected_villagers()
				if not builders.is_empty():
					_cmd_build(builders, pending_build_key, hit.x, hit.z, pending_build_rot)
					_spawn_order_marker(hit, Color(0.32, 0.96, 0.56))
					_play_ui_sound("order_ack")
			if not shift:
				cancel_mode()
			return
		InputMode.BRUSH:
			_cmd_cast_brush(pending_brush_key, hit.x, hit.z)
			_spawn_order_marker(hit, Color(1.0, 0.72, 0.88))
			cancel_mode()
			return
		InputMode.HERO_SKILL:
			var picked := _pick_entity_at(screen_pos)
			var target_uid := int(picked["id"]) if picked["type"] == "unit" else -1
			_cmd_cast_hero_skill(pending_hero_id, pending_hero_slot, hit.x, hit.z, target_uid)
			_spawn_order_marker(hit, Color(1.0, 0.78, 0.24))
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

	var picked := _pick_entity_at(screen_pos)
	var hit := _raycast_ground(screen_pos)
	var villagers := _get_selected_villagers()

	if picked["type"] == "unit":
		var tid: int = int(picked["id"])
		var rec := world.get_unit_record(tid)
		if int(rec.get("team", -1)) != world.local_team:
			_cmd_attack_unit(world.selected_unit_ids, tid)
			_spawn_order_marker(rec.get("target_pos", hit), Color(1.0, 0.24, 0.18))
			_play_ui_sound("order_ack")
			return

	elif picked["type"] == "building":
		var bid: int = int(picked["id"])
		var rec := world.get_building_record(bid)
		var bpos: Vector3 = rec.get("pos", hit)
		if int(rec.get("team", -1)) != world.local_team:
			_cmd_attack_building(world.selected_unit_ids, bid)
			_spawn_order_marker(bpos, Color(1.0, 0.24, 0.18))
			_play_ui_sound("order_ack")
			return
		else:
			var kind: int = int(rec.get("kind", -1))
			var hp: float = float(rec.get("hp", 1.0))
			var max_hp: float = float(rec.get("max_hp", 1.0))
			var constructed := (int(rec.get("flags", 0)) & 1) != 0
			if not villagers.is_empty() and (not constructed or hp < max_hp * 0.99):
				_cmd_repair(villagers, bid)
				_spawn_order_marker(bpos, Color(0.35, 0.95, 0.55))
				_play_ui_sound("order_ack")
				return
			elif kind == 5 and not villagers.is_empty(): # Rice Farm
				_cmd_gather_farm(villagers, bid)
				_spawn_order_marker(bpos, Color(0.95, 0.85, 0.32))
				_play_ui_sound("order_ack")
				return
			else:
				_cmd_garrison(world.selected_unit_ids, bid)
				_spawn_order_marker(bpos, Color(0.45, 0.85, 1.0))
				_play_ui_sound("order_ack")
				return

	elif picked["type"] == "animal":
		_cmd_hunt_animal(world.selected_unit_ids, int(picked["id"]))
		_spawn_order_marker(hit, Color(1.0, 0.56, 0.20))
		_play_ui_sound("order_ack")
		return

	# Check nearby resource node for villager gathering
	if not villagers.is_empty():
		var res_id := world.find_nearest_resource_id(hit, 3.8)
		if res_id >= 0:
			_cmd_gather(villagers, res_id)
			_spawn_order_marker(hit, Color(0.42, 0.95, 0.56))
			_play_ui_sound("order_ack")
			return

	# Default ground move
	_cmd_move(world.selected_unit_ids, hit.x, hit.z, false)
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
		if not my_units.is_empty() and world.sim_bridge != null:
			center /= float(my_units.size())
			world.sim_bridge.CmdMove(my_units, center.x + 8.0, center.z + 6.0, false)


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
		var lim := world.world_size * 0.47
		target_focus.x = clampf(target_focus.x, -lim, lim)
		target_focus.z = clampf(target_focus.z, -lim, lim)
		target_focus.y = maxf(0.0, world.sample_terrain_height(target_focus.x, target_focus.z))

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
	camera.far = 480.0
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
		sobel_mat.set_shader_parameter("outline_thickness", 1.08)
		sobel_mat.set_shader_parameter("fade_start", 58.0)
		sobel_mat.set_shader_parameter("fade_end", 115.0)

		var qmi := MeshInstance3D.new()
		qmi.name = "SobelInkPostQuad"
		qmi.mesh = quad
		qmi.material_override = sobel_mat
		qmi.extra_cull_margin = 16384.0
		qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		camera.add_child(qmi)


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

	_target_decal = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.90
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 8
	_target_decal.mesh = ring
	_target_decal_mat = StandardMaterial3D.new()
	_target_decal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_target_decal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_target_decal_mat.albedo_color = Color(1.0, 0.72, 0.85, 0.85)
	_target_decal_mat.emission_enabled = true
	_target_decal_mat.emission = Color(1.0, 0.72, 0.85)
	_target_decal_mat.emission_energy_multiplier = 2.6
	_target_decal.material_override = _target_decal_mat
	_target_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_decal.visible = false
	add_child(_target_decal)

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


func _update_3d_cursors(_delta: float) -> void:
	var mp := get_viewport().get_mouse_position()
	_last_ground_hit = _raycast_ground(mp)

	if input_mode == InputMode.BUILD:
		_build_ghost.visible = true
		_target_decal.visible = false
		_build_ghost.position = _last_ground_hit + Vector3(0, 1.2, 0)
		_build_ghost.rotation.y = pending_build_rot
		var d := pending_build_radius * 1.7
		_build_ghost.scale = Vector3(d, 1.0, d)
		_last_build_valid = _last_ground_hit.y > 0.12 and absf(_last_ground_hit.x) < world.world_size * 0.46 and absf(_last_ground_hit.z) < world.world_size * 0.46
		_build_ghost_mat.albedo_color = Color(0.24, 0.96, 0.48, 0.45) if _last_build_valid else Color(0.98, 0.22, 0.18, 0.52)
	elif input_mode == InputMode.BRUSH or input_mode == InputMode.HERO_SKILL:
		_build_ghost.visible = false
		_target_decal.visible = true
		var rad := pending_brush_radius if input_mode == InputMode.BRUSH else pending_skill_radius
		_target_decal.position = _last_ground_hit + Vector3(0, 0.22, 0)
		_target_decal.scale = Vector3(rad, 1.0, rad)
		var col := Color(1.0, 0.62, 0.80, 0.85)
		if input_mode == InputMode.BRUSH:
			if pending_brush_key == "thunder":
				col = Color(0.65, 0.88, 1.0, 0.88)
			elif pending_brush_key == "gale":
				col = Color(0.32, 0.92, 0.82, 0.88)
		else:
			col = Color(1.0, 0.78, 0.24, 0.88)
		_target_decal_mat.albedo_color = col
		_target_decal_mat.emission = col
	else:
		_build_ghost.visible = false
		_target_decal.visible = false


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
	if nm != null and nm.has_method("send_cmd"):
		nm.send_cmd(cmd_name, args)


func _cmd_move(unit_ids: PackedInt32Array, x: float, z: float, attack_move: bool) -> void:
	if _is_net_client():
		_send_net_cmd("move", [unit_ids, x, z, attack_move])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdMove(unit_ids, x, z, attack_move)


func _cmd_attack_unit(unit_ids: PackedInt32Array, target_uid: int) -> void:
	if _is_net_client():
		_send_net_cmd("attack_unit", [unit_ids, target_uid])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdAttackUnit(unit_ids, target_uid)


func _cmd_attack_building(unit_ids: PackedInt32Array, target_bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("attack_building", [unit_ids, target_bid])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdAttackBuilding(unit_ids, target_bid)


func _cmd_hunt_animal(unit_ids: PackedInt32Array, animal_id: int) -> void:
	if _is_net_client():
		_send_net_cmd("hunt_animal", [unit_ids, animal_id])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdHuntAnimal(unit_ids, animal_id)


func _cmd_gather(unit_ids: PackedInt32Array, res_id: int) -> void:
	if _is_net_client():
		_send_net_cmd("gather", [unit_ids, res_id])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdGather(unit_ids, res_id)


func _cmd_gather_farm(unit_ids: PackedInt32Array, farm_bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("gather_farm", [unit_ids, farm_bid])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdGatherFarm(unit_ids, farm_bid)


func _cmd_build(unit_ids: PackedInt32Array, bldg_key: String, x: float, z: float, rot: float) -> void:
	if _is_net_client():
		_send_net_cmd("build", [unit_ids, bldg_key, x, z, rot])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdBuild(unit_ids, bldg_key, x, z, rot)


func _cmd_repair(unit_ids: PackedInt32Array, bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("repair", [unit_ids, bid])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdRepair(unit_ids, bid)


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


func _cmd_cast_hero_skill(hero_id: int, slot_index: int, x: float, z: float, target_uid: int) -> void:
	if _is_net_client():
		_send_net_cmd("cast_hero_skill", [hero_id, slot_index, x, z, target_uid])
	elif world.sim_bridge != null:
		world.sim_bridge.CmdCastHeroSkill(hero_id, slot_index, x, z, target_uid)
