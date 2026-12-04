extends Control
class_name MinimapView

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Crystal-Clear AAA Ukiyo-e Tactical Minimap
# - Distinct outlined silhouettes: Town Center / Castle crown, Buildings, Heroes,
#   Squad Commanders, pulsing Golden "!" Quests, Vermilion Torii Gates, Treasures,
#   Enterprises, Explored Gold/Stone veins, & Tactical Spotted/Attack Sonar Pings.
# - Interactive hover callout badge explaining any hovered icon on the map!
# - GPU-accelerated L8 Fog-of-War scroll shader + crisp compact legend strip.
# =============================================================================

const FOG_SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D fog_tex : filter_linear, repeat_disable;

// Bit-exact integer PCG2D hash using pure ivec2 coordinates:
// mathematically impossible to produce float/FMA tile seams or vertical/horizontal stripes!
float mhash_i(ivec2 c) {
	uvec2 q = uvec2(c + ivec2(1048576));
	uint h = q.x * 374761393u + q.y * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 0x00ffffffu) * (1.0 / 16777216.0);
}

float mnoise(vec2 p) {
	vec2 fl = floor(p);
	ivec2 i = ivec2(fl);
	vec2 f = p - fl;
	// C2-continuous quintic Hermite curve for seamless silky Ukiyo-e clouds
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = mhash_i(i);
	float b = mhash_i(i + ivec2(1, 0));
	float c = mhash_i(i + ivec2(0, 1));
	float d = mhash_i(i + ivec2(1, 1));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float mfbm(vec2 p) {
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float v = 0.0;
	float amp = 0.54;
	for (int k = 0; k < 3; k++) {
		v += amp * mnoise(p);
		p = rot * p * 2.03 + vec2(11.7, 7.3);
		amp *= 0.48;
	}
	return v;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float f = texture(fog_tex, UV).r * 255.0;
	float exp_t = smoothstep(0.15, 0.85, f);
	float vis_t = smoothstep(1.15, 1.85, f);
	vec2 p0 = UV * 5.2 + vec2(TIME * 0.028, -TIME * 0.016);
	float w1 = mfbm(p0);
	vec2 swirl = vec2(w1 - 0.5, mfbm(p0 + vec2(4.7, 8.3)) - 0.5) * 1.15;
	float c1 = mfbm(p0 + swirl * 0.65);
	float c2 = mfbm(p0 * 1.85 - swirl * 0.55 + vec2(9.2, 3.6));
	float ch = c1 * 0.62 + c2 * 0.38;
	vec3 deep_c = mix(vec3(0.15, 0.20, 0.36), vec3(0.17, 0.33, 0.42), c1);
	vec3 mid_c  = mix(vec3(0.44, 0.40, 0.62), vec3(0.72, 0.49, 0.57), c2);
	vec3 hi_c   = vec3(0.92, 0.85, 0.72);
	vec3 unexplored = mix(mix(deep_c, mid_c, smoothstep(0.24, 0.58, ch)), hi_c, smoothstep(0.56, 0.86, ch));
	vec3 explored = mix(base.rgb, vec3(0.16, 0.20, 0.34), 0.48);
	COLOR = vec4(mix(unexplored, mix(explored, base.rgb, vis_t), exp_t), 1.0);
}
"""

var world: WorldController
var cam_input: RtsCameraInput

var _base_tex: ImageTexture
var _fog_img: Image
var _fog_tex: ImageTexture
var _fog_mat: ShaderMaterial
var _terrain_rect: TextureRect

var _last_fog_ver: int = -1
var _dragging_lmb: bool = false
var _redraw_accum: float = 0.0
var _pulse_time: float = 0.0
var _cached_sacred_sites: Array = []
var _cached_sacred_victory_team: int = -1
var _sacred_poll_accum: float = 0.0

# Interactive minimap icon hit-targets for live hover tooltips + tactical sonar pings
var _hover_markers: Array[Dictionary] = [] # { pos: Vector2, rad: float, label: String, col: Color }
var _tactical_pings: Array[Dictionary] = [] # { world_pos: Vector3, col: Color, life: float, max_life: float }
var _hover_pos: Vector2 = Vector2(-999.0, -999.0)
var _hover_active: bool = false
var _hover_pill: PanelContainer
var _hover_lbl: Label
var _legend_bar: PanelContainer


func setup(p_world: WorldController, p_cam: RtsCameraInput) -> void:
	world = p_world
	cam_input = p_cam
	custom_minimum_size = Vector2(100.0, 100.0)

	_build_base_terrain_image()
	_build_gpu_fog_layer()
	_build_compass_kanji_overlay()
	_build_hover_pill_and_legend()
	_refresh_fog_texture()

	if world != null and world.has_signal("tactical_ping"):
		if not world.is_connected("tactical_ping", Callable(self, "add_ping")):
			world.connect("tactical_ping", Callable(self, "add_ping"))


func add_ping(world_pos: Vector3, ping_kind: String = "enemy_spotted") -> void:
	var col := Color(1.0, 0.22, 0.18)
	if ping_kind == "quest":
		col = Color(1.0, 0.84, 0.26)
	elif ping_kind == "rally" or ping_kind == "order":
		col = Color(0.32, 0.96, 0.56)
	elif ping_kind == "sacred":
		col = Color(1.0, 0.72, 0.24)
	_tactical_pings.append({
		"world_pos": world_pos,
		"col": col,
		"life": 2.8,
		"max_life": 2.8,
	})
	if _tactical_pings.size() > 12:
		_tactical_pings.pop_front()
	queue_redraw()


func _process(delta: float) -> void:
	if world == null:
		return
	var dt := minf(delta, 0.05)
	_pulse_time += dt

	if not _tactical_pings.is_empty():
		for i in range(_tactical_pings.size() - 1, -1, -1):
			_tactical_pings[i]["life"] = float(_tactical_pings[i]["life"]) - dt
			if float(_tactical_pings[i]["life"]) <= 0.0:
				_tactical_pings.remove_at(i)

	var fog_ver: int = int(world.latest_snapshot.get("fog_version", -1))
	if fog_ver != _last_fog_ver:
		_last_fog_ver = fog_ver
		_refresh_fog_texture()
	_sacred_poll_accum += dt
	if _sacred_poll_accum >= 0.16:
		_sacred_poll_accum = 0.0
		_poll_sacred_sites_state()
	_redraw_accum += dt
	if _redraw_accum >= 0.065:
		_redraw_accum = 0.0
		queue_redraw()
		_update_hover_callout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover_active = false
		if _hover_pill != null:
			_hover_pill.visible = false


func _poll_sacred_sites_state() -> void:
	_cached_sacred_sites.clear()
	_cached_sacred_victory_team = -1
	if world == null:
		return
	var sb := world.sim_bridge
	if sb != null and sb.has_method("GetSacredSites"):
		var raw: Variant = sb.call("GetSacredSites")
		if raw is Array:
			_cached_sacred_sites = raw as Array
	if _cached_sacred_sites.is_empty():
		var snap_sites: Variant = world.latest_snapshot.get("sacred_sites", [])
		if snap_sites is Array:
			_cached_sacred_sites = snap_sites as Array

	if sb != null and sb.has_method("GetHudState"):
		var hs: Variant = sb.call("GetHudState")
		if hs is Dictionary:
			_cached_sacred_victory_team = int((hs as Dictionary).get("sacred_victory_team", -1))
	if _cached_sacred_victory_team < 0:
		_cached_sacred_victory_team = int(world.latest_snapshot.get("sacred_victory_team", -1))


func _gui_input(event: InputEvent) -> void:
	if world == null or cam_input == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_lmb = mb.pressed
			if mb.pressed:
				_move_camera_to_local(mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var wp := _local_to_world(mb.position)
			var nm := get_node_or_null("/root/NetworkManager")
			var is_client: bool = nm != null and nm.has_method("is_net_client") and bool(nm.call("is_net_client"))
			if not world.selected_unit_ids.is_empty():
				if is_client:
					nm.call("send_game_cmd", "move", [world.selected_unit_ids, wp.x, wp.z, false, mb.shift_pressed])
				elif world.sim_bridge != null:
					world.sim_bridge.CmdMove(world.selected_unit_ids, wp.x, wp.z, false, mb.shift_pressed)
				add_ping(wp, "order")
				var sm := get_node_or_null("/root/SoundManager")
				if sm != null and sm.has_method("play"):
					sm.play("order_ack", -5.0, 0.04, 60)
			elif world.selected_building_id >= 0:
				if is_client:
					nm.call("send_game_cmd", "set_rally_point", [world.selected_building_id, wp.x, wp.z])
				elif world.sim_bridge != null:
					world.sim_bridge.CmdSetRallyPoint(world.selected_building_id, wp.x, wp.z)
				add_ping(wp, "rally")
				var sm2 := get_node_or_null("/root/SoundManager")
				if sm2 != null and sm2.has_method("play"):
					sm2.play("order_ack", -5.0, 0.04, 60)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_hover_pos = mm.position
		_hover_active = true
		_update_hover_callout()
		if _dragging_lmb:
			_move_camera_to_local(mm.position)
			accept_event()


func _update_hover_callout() -> void:
	if _hover_pill == null or _hover_lbl == null:
		return
	if not _hover_active or _hover_markers.is_empty():
		_hover_pill.visible = false
		return
	var best_label := ""
	var best_col := Color(0.98, 0.88, 0.56)
	var best_d := 12.0
	for m in _hover_markers:
		var mp: Vector2 = m["pos"] as Vector2
		var d := _hover_pos.distance_to(mp)
		var hit_r: float = maxf(7.5, float(m.get("rad", 7.0)))
		if d <= hit_r and d < best_d:
			best_d = d
			best_label = str(m["label"])
			best_col = m["col"] as Color
	if best_label.is_empty():
		_hover_pill.visible = false
		return
	_hover_lbl.text = best_label
	_hover_lbl.add_theme_color_override("font_color", best_col)
	_hover_pill.reset_size()
	var psz := _hover_pill.get_combined_minimum_size()
	var px := clampf(_hover_pos.x - psz.x * 0.5, 4.0, maxf(4.0, size.x - psz.x - 4.0))
	var py := clampf(_hover_pos.y - psz.y - 10.0, 4.0, maxf(4.0, size.y - psz.y - 22.0))
	_hover_pill.position = Vector2(px, py)
	_hover_pill.visible = true


func _world_to_map(wx: float, wz: float, pad: float = 3.0) -> Vector2:
	var half := world.world_size * 0.5
	var inv_w := 1.0 / maxf(1.0, world.world_size)
	return Vector2(
		clampf((wx + half) * inv_w * size.x, pad, size.x - pad),
		clampf((wz + half) * inv_w * size.y, pad, size.y - pad)
	)


func _draw_star(center: Vector2, outer_r: float, inner_r: float, fill: Color, outline: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + float(i) * (PI / 5.0)
		var r := outer_r if (i % 2 == 0) else inner_r
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	draw_colored_polygon(pts, fill)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	draw_polyline(closed, outline, 1.2, true)


func _draw_torii_icon(mp: Vector2, fill_col: Color, rim_col: Color) -> void:
	# Crisp miniature Ukiyo-e Torii gate silhouette (top kasagi roof + nuki beam + 2 pillars)
	draw_circle(mp, 5.6, Color(0.06, 0.04, 0.08, 0.85))
	draw_arc(mp, 5.6, 0.0, TAU, 16, rim_col, 1.3, true)
	draw_line(mp + Vector2(-4.2, -2.5), mp + Vector2(4.2, -2.5), fill_col, 2.0, true)
	draw_line(mp + Vector2(-3.2, -0.7), mp + Vector2(3.2, -0.7), rim_col, 1.2, true)
	draw_line(mp + Vector2(-2.2, -2.2), mp + Vector2(-2.2, 3.4), fill_col, 1.6, true)
	draw_line(mp + Vector2(2.2, -2.2), mp + Vector2(2.2, 3.4), fill_col, 1.6, true)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if world == null:
		draw_rect(rect, Color(0.08, 0.07, 0.11, 0.96), true)
		return
	var snap: Dictionary = world.latest_snapshot
	if snap.is_empty():
		return

	_hover_markers.clear()
	var ink_outline := Color(0.05, 0.04, 0.07, 0.95)
	var local_t := world.local_team

	# 1. Explored Strategic Resource Veins (Gold mines & Stone quarries — subtle gleaming diamonds!)
	var r_count: int = int(snap.get("resource_count", 0))
	var r_kinds: PackedInt32Array = snap.get("res_kinds", PackedInt32Array())
	var r_pos: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
	for i in range(r_count):
		var rk := r_kinds[i]
		if rk != 4 and rk != 5: # 4 = GoldMine, 5 = StoneMine
			continue
		var rp := r_pos[i]
		if not _is_pos_explored(rp.x, rp.z):
			continue
		var mp := _world_to_map(rp.x, rp.z, 3.0)
		var rcol := Color(1.0, 0.84, 0.18, 0.92) if rk == 4 else Color(0.76, 0.84, 0.92, 0.88)
		var rr := 2.4
		var rdia := PackedVector2Array([
			mp + Vector2(0, -rr), mp + Vector2(rr, 0), mp + Vector2(0, rr), mp + Vector2(-rr, 0)
		])
		draw_colored_polygon(rdia, rcol)
		draw_polyline(PackedVector2Array([rdia[0], rdia[1], rdia[2], rdia[3], rdia[0]]), ink_outline, 0.9, true)
		_hover_markers.append({ "pos": mp, "rad": 6.5, "label": "Золотая жила" if rk == 4 else "Каменоломня", "col": rcol })

	# 2. Buildings — crisp hierarchy: Town Center / Castle (large crowned icon) vs Normal Buildings vs Walls
	var b_count: int = int(snap.get("building_count", 0))
	var b_pos: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var b_kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	for i in range(b_count):
		var p := b_pos[i]
		var team := b_teams[i]
		var bk := b_kinds[i] if i < b_kinds.size() else 1
		if team != local_t and not _is_pos_explored(p.x, p.z):
			continue
		var mp := _world_to_map(p.x, p.z, 4.0)
		var is_mine := (team == local_t)
		var is_ally := (not is_mine) and team >= 0 and team < 6 and world.has_method("is_allied_team") and bool(world.call("is_allied_team", team))
		var is_neutral := (team >= 6)
		var base_col := Color(0.24, 0.72, 1.0) if is_mine else (Color(0.28, 0.78, 1.0) if is_ally else (Color(0.74, 0.68, 0.56) if is_neutral else Color(0.96, 0.24, 0.22)))
		if not is_mine and not is_ally and not is_neutral:
			var tc := world.get_team_color(team)
			base_col = tc.lerp(Color(1.0, 0.24, 0.20), 0.35)
		elif is_mine:
			base_col = world.get_team_color(team).lerp(Color(0.32, 0.86, 1.0), 0.38)

		if bk == 0 or bk == 15: # Town Center or Castle — unmistakable crowned base icon!
			var sz := 8.8 if bk == 0 else 8.0
			var hsz := sz * 0.5
			var br := Rect2(mp - Vector2(hsz, hsz), Vector2(sz, sz))
			draw_rect(br.grow(1.4), ink_outline, true)
			draw_rect(br, base_col, true)
			draw_rect(br, Color(1.0, 0.90, 0.42, 0.98) if is_mine else Color(1.0, 0.82, 0.76, 0.92), false, 1.5)
			# Crisp interior gold crest cross
			draw_line(mp + Vector2(-2.2, 0.0), mp + Vector2(2.2, 0.0), Color(1.0, 0.96, 0.78), 1.3)
			draw_line(mp + Vector2(0.0, -2.2), mp + Vector2(0.0, 2.2), Color(1.0, 0.96, 0.78), 1.3)
			var btitle := ("Ваша Ратуша" if bk == 0 else "Ваш Замок") if is_mine else (("Союзная постройка" if is_ally else ("Вражеская Ратуша" if bk == 0 else "Вражеский Замок")))
			_hover_markers.append({ "pos": mp, "rad": 9.0, "label": btitle, "col": Color(0.46, 0.92, 1.0) if (is_mine or is_ally) else Color(1.0, 0.42, 0.38) })
		elif bk == 13 or bk == 14: # Wall / Gate — compact masonry dot
			var wr := Rect2(mp - Vector2(1.8, 1.8), Vector2(3.6, 3.6))
			draw_rect(wr.grow(0.7), ink_outline, true)
			draw_rect(wr, base_col.lerp(Color(0.82, 0.84, 0.88), 0.35), true)
		else:
			var sz := 5.6 if is_mine else (5.0 if is_ally else (4.4 if is_neutral else 5.2))
			var hsz := sz * 0.5
			var br := Rect2(mp - Vector2(hsz, hsz), Vector2(sz, sz))
			draw_rect(br.grow(1.0), ink_outline, true)
			draw_rect(br, base_col, true)
			if is_mine or is_ally:
				draw_rect(br, Color(0.75, 0.94, 1.0, 0.88) if is_ally else Color(0.96, 0.94, 0.84, 0.88), false, 1.0)
			var bname := "Ваша постройка" if is_mine else ("Союзная постройка" if is_ally else ("Нейтральная деревня" if is_neutral else "Вражеская постройка"))
			if bk == 12:
				bname = "Ваша Башня" if is_mine else "Вражеская Башня"
			elif bk == 16:
				bname = "Алтарь Героя"
			elif bk == 17:
				bname = "Казармы Демонов"
			_hover_markers.append({ "pos": mp, "rad": 7.0, "label": bname, "col": Color(0.60, 0.92, 1.0) if is_mine else (Color(0.90, 0.84, 0.70) if is_neutral else Color(1.0, 0.45, 0.40)) })

	# 3. Explored Neutral Enterprises (Trade & Resource Camps)
	var ent_raw: Variant = snap.get("enterprises", [])
	if ent_raw is Array:
		for e_var in (ent_raw as Array):
			if not (e_var is Dictionary):
				continue
			var ent: Dictionary = e_var as Dictionary
			var estatus := int(ent.get("status", 0))
			if estatus == 3:
				continue
			var ex := float(ent.get("x", 0.0))
			var ez := float(ent.get("z", 0.0))
			if not _is_pos_explored(ex, ez):
				continue
			var mp := _world_to_map(ex, ez, 5.0)
			var ename := str(ent.get("name", "Артель"))
			if estatus == 2:
				var ally_team := int(ent.get("allied_team", -1))
				var sq_col := Color(0.24, 0.94, 0.54, 0.98) if ally_team == local_t else world.get_team_color(ally_team)
				var sq_rect := Rect2(mp - Vector2(3.5, 3.5), Vector2(7.0, 7.0))
				draw_rect(sq_rect.grow(1.1), ink_outline, true)
				draw_rect(sq_rect, sq_col, true)
				draw_rect(sq_rect, Color(1.0, 0.90, 0.38), false, 1.3)
				_hover_markers.append({ "pos": mp, "rad": 8.0, "label": "Союзная артель: " + ename, "col": Color(0.36, 0.98, 0.64) })
			else:
				var er := 4.4
				var edia := PackedVector2Array([
					mp + Vector2(0.0, -er), mp + Vector2(er, 0.0), mp + Vector2(0.0, er), mp + Vector2(-er, 0.0)
				])
				draw_colored_polygon(edia, Color(0.98, 0.74, 0.22, 0.96))
				draw_polyline(PackedVector2Array([edia[0], edia[1], edia[2], edia[3], edia[0]]), ink_outline, 1.4, true)
				_hover_markers.append({ "pos": mp, "rad": 8.0, "label": "Артель (квест): " + ename, "col": Color(1.0, 0.84, 0.34) })

	# 4. Explored Treasures / Relics
	var tr_raw: Variant = snap.get("treasures", [])
	if tr_raw is Array:
		for tv in (tr_raw as Array):
			if not (tv is Dictionary):
				continue
			var tr: Dictionary = tv as Dictionary
			if bool(tr.get("claimed", false)):
				continue
			var tx := float(tr.get("x", 0.0))
			var tz := float(tr.get("z", 0.0))
			if not _is_pos_explored(tx, tz):
				continue
			var mp := _world_to_map(tx, tz, 4.5)
			var trect := Rect2(mp - Vector2(2.6, 2.2), Vector2(5.2, 4.4))
			draw_rect(trect.grow(1.0), ink_outline, true)
			draw_rect(trect, Color(1.0, 0.78, 0.20, 0.98), true)
			draw_line(mp + Vector2(-2.4, 0.0), mp + Vector2(2.4, 0.0), Color(0.45, 0.22, 0.06), 1.1)
			_hover_markers.append({ "pos": mp, "rad": 7.5, "label": "Клад: " + str(tr.get("name", "Сокровище")), "col": Color(1.0, 0.86, 0.34) })

	# 5. Units (crisp white-rimmed friendly dots, pulsing crimson enemies, gold Star for Heroes & flag for Commanders!)
	var u_count: int = int(snap.get("unit_count", 0))
	var u_pos: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var u_teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var u_kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var u_flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	for i in range(u_count):
		var p := u_pos[i]
		var team := u_teams[i]
		var k := u_kinds[i]
		var fl := u_flags[i] if i < u_flags.size() else 0
		# 100% True Stealth Invisibility for opponent Shinobi/IgaJonin — NO minimap dot ever!
		if team != local_t and (k == 5 or k == 13) and (fl & (1 << 5)) != 0:
			continue
		var is_mine := (team == local_t)
		var is_ally := (not is_mine) and team >= 0 and team < 6 and world.has_method("is_allied_team") and bool(world.call("is_allied_team", team))
		if not is_mine and not is_ally and not _is_pos_visible(p.x, p.z):
			continue
		var mp := _world_to_map(p.x, p.z, 3.0)
		var is_hero := k == 15 or k == 16 or k == 17 or k == 22 or k == 30 or k == 31
		var is_cmd := (fl & (1 << 19)) != 0
		var is_enemy := (not is_mine) and (not is_ally) and (team < 6)

		if is_hero:
			var star_fill := Color(1.0, 0.90, 0.28) if is_mine else (Color(0.28, 0.78, 1.0) if is_ally else Color(1.0, 0.28, 0.22))
			draw_arc(mp, 6.2, 0.0, TAU, 16, Color(star_fill.r, star_fill.g, star_fill.b, 0.72), 1.4, true)
			_draw_star(mp, 5.2, 2.4, star_fill, ink_outline)
			_hover_markers.append({ "pos": mp, "rad": 8.5, "label": "Ваш Герой" if is_mine else ("Союзный Герой" if is_ally else "Вражеский Герой"), "col": star_fill })
		elif is_cmd and is_mine:
			draw_circle(mp, 3.8, ink_outline)
			draw_circle(mp, 2.7, Color(1.0, 0.84, 0.28))
			draw_line(mp + Vector2(0, -1.0), mp + Vector2(0, -6.2), Color(1.0, 0.94, 0.62), 1.4)
			draw_rect(Rect2(mp + Vector2(0.4, -6.2), Vector2(3.6, 2.5)), Color(0.24, 0.82, 1.0), true)
			_hover_markers.append({ "pos": mp, "rad": 7.5, "label": "Командир отряда (Знамя)", "col": Color(1.0, 0.90, 0.42) })
		else:
			var r := 2.3 if (is_mine or is_ally) else (2.6 if is_enemy else 1.8)
			var ucol := Color(0.36, 0.94, 1.0) if is_mine else (Color(0.28, 0.78, 1.0) if is_ally else (Color(1.0, 0.22, 0.20) if is_enemy else Color(0.84, 0.80, 0.68)))
			draw_circle(mp, r + 0.8, ink_outline)
			draw_circle(mp, r, ucol)
			if is_enemy:
				_hover_markers.append({ "pos": mp, "rad": 7.0, "label": "Вражеский отряд!", "col": Color(1.0, 0.34, 0.30) })

	# 6. UNMISTAKABLE Golden Quest Objective Markers ("!" diamond badges!)
	var qh_raw: Variant = snap.get("quest_hints", [])
	if qh_raw is Array:
		var q_idx := 0
		for q_var in (qh_raw as Array):
			q_idx += 1
			if not (q_var is Dictionary):
				continue
			var qh: Dictionary = q_var as Dictionary
			if bool(qh.get("completed", false)):
				continue
			var qx := float(qh.get("x", 0.0))
			var qz := float(qh.get("z", 0.0))
			var is_act := bool(qh.get("active", false))
			var is_disc := bool(qh.get("discovered", true))
			if not is_disc and not is_act and not _is_pos_explored(qx, qz):
				continue
			var qlabel := str(qh.get("title", qh.get("name", "Квест Сэнгоку")))
			var mp := _world_to_map(qx, qz, 7.0)
			var pulse := 0.5 + 0.5 * sin(_pulse_time * 4.4 + float(q_idx) * 1.3)

			# Pulsing outer beacon ring so quests are NEVER missed on the map!
			var ring_r := 7.2 + pulse * (3.6 if is_act else 2.0)
			draw_arc(mp, ring_r, 0.0, TAU, 18, Color(1.0, 0.86, 0.24, 0.42 + 0.45 * pulse), 1.6 if is_act else 1.2, true)
			# Crisp golden diamond shield
			var qr := 6.2 if is_act else 5.4
			var qdia := PackedVector2Array([
				mp + Vector2(0.0, -qr), mp + Vector2(qr, 0.0), mp + Vector2(0.0, qr), mp + Vector2(-qr, 0.0)
			])
			draw_colored_polygon(qdia, Color(1.0, 0.82, 0.18, 0.98) if is_act else Color(0.95, 0.72, 0.22, 0.94))
			draw_polyline(PackedVector2Array([qdia[0], qdia[1], qdia[2], qdia[3], qdia[0]]), ink_outline, 1.6, true)
			# Bold crisp "!" glyph drawn directly inside the golden quest diamond
			draw_line(mp + Vector2(0.0, -3.2), mp + Vector2(0.0, 0.8), ink_outline, 2.0, true)
			draw_circle(mp + Vector2(0.0, 2.7), 1.15, ink_outline)
			_hover_markers.append({ "pos": mp, "rad": 10.0, "label": "! Квест: " + qlabel, "col": Color(1.0, 0.90, 0.34) })

	# 7. 3 Sacred Torii Sites (iconic mini-Torii silhouettes!)
	if not _cached_sacred_sites.is_empty():
		var pulse_gold := 0.5 + 0.5 * sin(_pulse_time * 5.2)
		var pulse_warn := 0.5 + 0.5 * sin(_pulse_time * 9.5)
		for s_var in _cached_sacred_sites:
			if not (s_var is Dictionary):
				continue
			var s: Dictionary = s_var as Dictionary
			var sx := float(s.get("x", 0.0))
			var sz := float(s.get("z", 0.0))
			var owner_team := int(s.get("owner_team", -1))
			var contested := bool(s.get("contested", false))
			var mp := _world_to_map(sx, sz, 7.0)

			if contested:
				draw_arc(mp, 7.6 + pulse_warn * 3.0, 0.0, TAU, 18, Color(1.0, 0.22, 0.18, 0.50 + 0.45 * pulse_warn), 2.0, true)
			elif _cached_sacred_victory_team >= 0 and owner_team == _cached_sacred_victory_team:
				draw_arc(mp, 8.0 + pulse_gold * 3.2, 0.0, TAU, 20, Color(1.0, 0.84, 0.24, 0.55 + 0.40 * pulse_gold), 2.0, true)

			var fill_col := Color(0.95, 0.28, 0.18, 0.98) if owner_team < 0 else (Color(0.32, 0.88, 1.0) if owner_team == local_t else world.get_team_color(owner_team))
			var rim_col := Color(1.0, 0.92, 0.52, 0.98)
			_draw_torii_icon(mp, fill_col, rim_col)
			var stxt := "Святилище Тории (нейтральное)" if owner_team < 0 else ("Ваше Святилище Тории" if owner_team == local_t else "Вражеское Святилище Тории")
			_hover_markers.append({ "pos": mp, "rad": 9.5, "label": stxt, "col": Color(1.0, 0.62, 0.42) if owner_team < 0 else fill_col })

	# 8. Expanding Tactical Sonar Pings (Enemy Spotted / Under Attack / Orders!)
	for ping in _tactical_pings:
		var wp: Vector3 = ping["world_pos"] as Vector3
		var life: float = float(ping["life"])
		var max_l: float = maxf(0.1, float(ping["max_life"]))
		var prog := 1.0 - clampf(life / max_l, 0.0, 1.0)
		var pcol: Color = ping["col"] as Color
		var mp := _world_to_map(wp.x, wp.z, 6.0)
		for wave in range(2):
			var wp_t := fmod(prog * 2.4 + float(wave) * 0.5, 1.0)
			var rad := lerpf(3.0, 19.0, wp_t)
			var alpha := (1.0 - wp_t) * (1.0 - prog * 0.55) * 0.95
			draw_arc(mp, rad, 0.0, TAU, 22, Color(pcol.r, pcol.g, pcol.b, alpha), 2.0, true)

	# 9. Camera Frustum Polygon
	if cam_input != null:
		var corners := cam_input.get_frustum_ground_corners()
		if corners.size() == 4:
			var poly := PackedVector2Array()
			for c in corners:
				poly.append(_world_to_map(c.x, c.y, 1.0))
			poly.append(poly[0])
			draw_polyline(poly, Color(1.0, 0.97, 0.86, 0.95), 1.7, true)

	# 10. Inner burnished-gold frame & lacquer L-ornaments
	var gold := Color(0.88, 0.72, 0.34, 0.92)
	var gold_hi := Color(0.99, 0.88, 0.52, 0.95)
	draw_rect(rect, gold, false, 1.5)
	var cl := 10.0
	var pad := 3.0
	var w := size.x
	var h := size.y
	draw_line(Vector2(pad, pad), Vector2(pad + cl, pad), gold_hi, 1.6)
	draw_line(Vector2(pad, pad), Vector2(pad, pad + cl), gold_hi, 1.6)
	draw_line(Vector2(w - pad, pad), Vector2(w - pad - cl, pad), gold_hi, 1.6)
	draw_line(Vector2(w - pad, pad), Vector2(w - pad, pad + cl), gold_hi, 1.6)
	draw_line(Vector2(pad, h - pad), Vector2(pad + cl, h - pad), gold_hi, 1.6)
	draw_line(Vector2(pad, h - pad), Vector2(pad, h - pad - cl), gold_hi, 1.6)
	draw_line(Vector2(w - pad, h - pad), Vector2(w - pad - cl, h - pad), gold_hi, 1.6)
	draw_line(Vector2(w - pad, h - pad), Vector2(w - pad, h - pad - cl), gold_hi, 1.6)


func _build_hover_pill_and_legend() -> void:
	# Compact translucent bottom legend bar inside minimap so players IMMEDIATELY know every symbol!
	_legend_bar = PanelContainer.new()
	_legend_bar.name = "MinimapLegendStrip"
	_legend_bar.anchor_left = 0.0
	_legend_bar.anchor_right = 1.0
	_legend_bar.anchor_top = 1.0
	_legend_bar.anchor_bottom = 1.0
	_legend_bar.offset_left = 3.0
	_legend_bar.offset_right = -3.0
	_legend_bar.offset_top = -18.0
	_legend_bar.offset_bottom = -2.0
	_legend_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lst := StyleBoxFlat.new()
	lst.bg_color = Color(0.045, 0.042, 0.065, 0.82)
	lst.set_corner_radius_all(3)
	lst.content_margin_left = 4.0
	lst.content_margin_right = 4.0
	lst.content_margin_top = 1.0
	lst.content_margin_bottom = 1.0
	_legend_bar.add_theme_stylebox_override("panel", lst)

	var leg_lbl := RichTextLabel.new()
	leg_lbl.bbcode_enabled = true
	leg_lbl.fit_content = true
	leg_lbl.scroll_active = false
	leg_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	leg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leg_lbl.add_theme_font_size_override("normal_font_size", 9)
	leg_lbl.text = "[center][color=#52e4ff]■[/color]База  [color=#ffda3a]![/color]Квест  [color=#ff5a3c]⛩[/color]Тории  [color=#ffd952]★[/color]Герой  [color=#ff423b]●[/color]Враг[/center]"
	_legend_bar.add_child(leg_lbl)
	add_child(_legend_bar)

	# Floating hover callout pill over hovered minimap icons
	_hover_pill = PanelContainer.new()
	_hover_pill.name = "MinimapHoverPill"
	_hover_pill.visible = false
	_hover_pill.z_index = 20
	_hover_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color(0.055, 0.048, 0.075, 0.94)
	hst.border_color = Color(0.92, 0.76, 0.36, 0.95)
	hst.set_border_width_all(1)
	hst.set_corner_radius_all(4)
	hst.content_margin_left = 6.0
	hst.content_margin_right = 6.0
	hst.content_margin_top = 2.0
	hst.content_margin_bottom = 2.0
	_hover_pill.add_theme_stylebox_override("panel", hst)

	_hover_lbl = Label.new()
	_hover_lbl.add_theme_font_size_override("font_size", 11)
	_hover_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_pill.add_child(_hover_lbl)
	add_child(_hover_pill)


func _build_compass_kanji_overlay() -> void:
	# Compact cardinal Kanji compass badges (北 N / 東 E / 西 W; South tucked above legend!)
	var specs := [
		{ "kanji": "北", "al": 0.5, "ar": 0.5, "at": 0.0, "ab": 0.0, "ox": -8.0,  "oy": 2.0,   "col": Color(1.0, 0.88, 0.44) },
		{ "kanji": "東", "al": 1.0, "ar": 1.0, "at": 0.5, "ab": 0.5, "ox": -18.0, "oy": -8.0,  "col": Color(0.90, 0.80, 0.56) },
		{ "kanji": "西", "al": 0.0, "ar": 0.0, "at": 0.5, "ab": 0.5, "ox": 2.0,   "oy": -8.0,  "col": Color(0.90, 0.80, 0.56) },
	]
	for sp in specs:
		var badge := PanelContainer.new()
		badge.anchor_left = float(sp["al"])
		badge.anchor_right = float(sp["ar"])
		badge.anchor_top = float(sp["at"])
		badge.anchor_bottom = float(sp["ab"])
		badge.offset_left = float(sp["ox"])
		badge.offset_top = float(sp["oy"])
		badge.offset_right = float(sp["ox"]) + 16.0
		badge.offset_bottom = float(sp["oy"]) + 16.0
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bst := StyleBoxFlat.new()
		bst.bg_color = Color(0.055, 0.048, 0.068, 0.84)
		bst.border_color = Color(0.88, 0.72, 0.34, 0.88)
		bst.set_border_width_all(1)
		bst.set_corner_radius_all(3)
		bst.set_content_margin_all(0)
		badge.add_theme_stylebox_override("panel", bst)

		var lbl := Label.new()
		lbl.text = str(sp["kanji"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var kf := JapaneseUiTheme.get_kanji_font()
		if kf != null:
			lbl.add_theme_font_override("font", kf)
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", sp["col"] as Color)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(lbl)
		add_child(badge)


func _build_base_terrain_image() -> void:
	var n := world.grid_size
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var heights := world.map_heights
	var bw := world.biome_weights

	for gz in range(n):
		for gx in range(n):
			var idx := gz * n + gx
			var h := heights[idx] if idx < heights.size() else 0.5
			var col: Color
			if h < 0.0:
				var d := clampf(-h / 2.2, 0.0, 1.0)
				col = Color(0.14, 0.58, 0.72).lerp(Color(0.05, 0.20, 0.44), d)
			else:
				var b4 := idx * 4
				var w_road := float(bw[b4 + 2]) / 255.0 if b4 + 3 < bw.size() else 0.0
				var w_rock := float(bw[b4 + 3]) / 255.0 if b4 + 3 < bw.size() else 0.0
				# Slightly toned-down earthy meadow so bright tactical building/quest/hero markers POP unmistakably!
				col = Color(0.22, 0.42, 0.20).lerp(Color(0.32, 0.50, 0.22), clampf(h / 4.5, 0.0, 1.0))
				if w_road > 0.28:
					col = col.lerp(Color(0.64, 0.52, 0.34), w_road)
				if w_rock > 0.35 or h > 4.2:
					col = col.lerp(Color(0.28, 0.32, 0.40), clampf(maxf(w_rock, (h - 4.2) * 0.25), 0.0, 0.85))
			img.set_pixel(gx, gz, col)

	_base_tex = ImageTexture.create_from_image(img)


func _build_gpu_fog_layer() -> void:
	var n := world.grid_size
	var init_fog := world.fog_bytes
	if init_fog.size() != n * n:
		init_fog = PackedByteArray()
		init_fog.resize(n * n)
		init_fog.fill(2)
	_fog_img = Image.create_from_data(n, n, false, Image.FORMAT_L8, init_fog)
	_fog_tex = ImageTexture.create_from_image(_fog_img)

	var sh := Shader.new()
	sh.code = FOG_SHADER_CODE
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = sh
	_fog_mat.set_shader_parameter("fog_tex", _fog_tex)

	_terrain_rect = TextureRect.new()
	_terrain_rect.name = "MinimapTerrainGPU"
	_terrain_rect.texture = _base_tex
	_terrain_rect.material = _fog_mat
	_terrain_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_terrain_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_terrain_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_terrain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terrain_rect.show_behind_parent = true
	add_child(_terrain_rect)


func _refresh_fog_texture() -> void:
	if _fog_img == null or _fog_tex == null or world == null:
		return
	var n := world.grid_size
	var fb := world.fog_bytes
	if fb.size() != n * n:
		return
	_fog_img.set_data(n, n, false, Image.FORMAT_L8, fb)
	_fog_tex.update(_fog_img)


func _is_pos_visible(wx: float, wz: float) -> bool:
	return _sample_fog(wx, wz) >= 2


func _is_pos_explored(wx: float, wz: float) -> bool:
	return _sample_fog(wx, wz) >= 1


func _sample_fog(wx: float, wz: float) -> int:
	var n := world.grid_size
	var fb := world.fog_bytes
	if fb.size() != n * n:
		return 2
	var half := world.world_size * 0.5
	var gx := clampi(int((wx + half) / world.world_size * float(n)), 0, n - 1)
	var gz := clampi(int((wz + half) / world.world_size * float(n)), 0, n - 1)
	return fb[gz * n + gx]


func _local_to_world(lp: Vector2) -> Vector3:
	var u := clampf(lp.x / maxf(1.0, size.x), 0.0, 1.0)
	var v := clampf(lp.y / maxf(1.0, size.y), 0.0, 1.0)
	var half := world.world_size * 0.5
	var wx := -half + u * world.world_size
	var wz := -half + v * world.world_size
	return Vector3(wx, world.sample_terrain_height(wx, wz), wz)


func _move_camera_to_local(lp: Vector2) -> void:
	cam_input.jump_to_world(_local_to_world(lp))
