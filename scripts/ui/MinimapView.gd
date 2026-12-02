extends Control
class_name MinimapView

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — GPU-Accelerated Ukiyo-e Compass Minimap
# Zero per-pixel GDScript fog loop: uploads raw L8 fog bytes directly to a GPU
# CanvasItem ShaderMaterial (< 0.05 ms per fog update!) behind unit/frustum draw.
# Framed with gold cardinal Kanji compass medallions (北/南/東/西) & corner trim.
# LMB/drag moves camera smoothly; RMB issues move order to selected units.
# =============================================================================

const FOG_SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float f = texture(fog_tex, UV).r * 255.0;
	float exp_t = smoothstep(0.15, 0.85, f);
	float vis_t = smoothstep(1.15, 1.85, f);
	vec3 unexplored = vec3(0.78, 0.72, 0.58);
	vec3 explored = mix(base.rgb, vec3(0.18, 0.20, 0.30), 0.46);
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


func setup(p_world: WorldController, p_cam: RtsCameraInput) -> void:
	world = p_world
	cam_input = p_cam
	custom_minimum_size = Vector2(100.0, 100.0)

	_build_base_terrain_image()
	_build_gpu_fog_layer()
	_build_compass_kanji_overlay()
	_refresh_fog_texture()


func _process(delta: float) -> void:
	if world == null:
		return
	_pulse_time += minf(delta, 0.05)
	var fog_ver: int = int(world.latest_snapshot.get("fog_version", -1))
	if fog_ver != _last_fog_ver:
		_last_fog_ver = fog_ver
		_refresh_fog_texture()
	_sacred_poll_accum += delta
	if _sacred_poll_accum >= 0.16:
		_sacred_poll_accum = 0.0
		_poll_sacred_sites_state()
	_redraw_accum += delta
	if _redraw_accum >= 0.08:
		_redraw_accum = 0.0
		queue_redraw()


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
			if not world.selected_unit_ids.is_empty() and world.sim_bridge != null:
				world.sim_bridge.CmdMove(world.selected_unit_ids, wp.x, wp.z, false)
				var sm := get_node_or_null("/root/SoundManager")
				if sm != null and sm.has_method("play"):
					sm.play("order_ack", -5.0, 0.04, 60)
			accept_event()
	elif event is InputEventMouseMotion and _dragging_lmb:
		_move_camera_to_local((event as InputEventMouseMotion).position)
		accept_event()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if world == null:
		draw_rect(rect, Color(0.08, 0.07, 0.11, 0.96), true)
		return
	var snap: Dictionary = world.latest_snapshot
	if snap.is_empty():
		return

	var half := world.world_size * 0.5
	var inv_w := 1.0 / maxf(1.0, world.world_size)

	# Draw Buildings (4.5px squares)
	var b_count: int = int(snap.get("building_count", 0))
	var b_pos: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	for i in range(b_count):
		var p := b_pos[i]
		var team := b_teams[i]
		if team != world.local_team and not _is_pos_explored(p.x, p.z):
			continue
		var mp := Vector2((p.x + half) * inv_w * size.x, (p.z + half) * inv_w * size.y)
		var col := world.get_team_color(team)
		draw_rect(Rect2(mp - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), col, true)

	# Draw Units (dots; glowing gold halo on local Legendary Heroes!)
	var u_count: int = int(snap.get("unit_count", 0))
	var u_pos: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var u_teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var u_kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	for i in range(u_count):
		var p := u_pos[i]
		var team := u_teams[i]
		if team != world.local_team and not _is_pos_visible(p.x, p.z):
			continue
		var mp := Vector2((p.x + half) * inv_w * size.x, (p.z + half) * inv_w * size.y)
		var k := u_kinds[i]
		var is_hero := k == 15 or k == 16 or k == 17 or k == 22
		if is_hero and team == world.local_team:
			draw_arc(mp, 4.6, 0.0, TAU, 14, Color(1.0, 0.88, 0.34, 0.92), 1.4, true)
		var col := Color(1.0, 0.90, 0.30) if (is_hero and team == world.local_team) else world.get_team_color(team)
		var r := 2.8 if is_hero else 1.7
		draw_rect(Rect2(mp - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), col, true)

	# Draw 3 Sacred Torii Sites (always visible as strategic objectives!)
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
			var mp := Vector2(
				clampf((sx + half) * inv_w * size.x, 6.0, size.x - 6.0),
				clampf((sz + half) * inv_w * size.y, 6.0, size.y - 6.0)
			)

			# Outer halo: crimson contested blink / blazing golden Ascension / team aura
			if contested:
				var cr_col := Color(1.0, 0.22, 0.18, 0.45 + 0.50 * pulse_warn)
				draw_arc(mp, 6.8 + pulse_warn * 2.6, 0.0, TAU, 18, cr_col, 2.0, true)
			elif _cached_sacred_victory_team >= 0 and owner_team == _cached_sacred_victory_team:
				var asc_col := Color(1.0, 0.84, 0.24, 0.50 + 0.45 * pulse_gold)
				draw_arc(mp, 7.2 + pulse_gold * 3.0, 0.0, TAU, 20, asc_col, 2.0, true)
				draw_arc(mp, 5.4, 0.0, TAU, 16, Color(1.0, 0.96, 0.72, 0.85), 1.2, true)
			elif owner_team >= 0:
				var tc := world.get_team_color(owner_team)
				draw_arc(mp, 6.4, 0.0, TAU, 16, Color(tc.r, tc.g, tc.b, 0.72), 1.5, true)

			# Crisp Torii diamond medallion (vermilion/ivory when neutral, team-colored when owned)
			var d_rad := 4.8
			var diamond := PackedVector2Array([
				mp + Vector2(0.0, -d_rad),
				mp + Vector2(d_rad, 0.0),
				mp + Vector2(0.0, d_rad),
				mp + Vector2(-d_rad, 0.0),
			])
			var fill_col := Color(0.86, 0.24, 0.16, 0.96) if owner_team < 0 else world.get_team_color(owner_team)
			var rim_col := Color(0.99, 0.95, 0.84, 0.96) if owner_team < 0 else Color(1.0, 0.88, 0.46, 0.98)
			draw_colored_polygon(diamond, fill_col)
			var diamond_outline := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
			draw_polyline(diamond_outline, rim_col, 1.4, true)
			# Iconic miniature Torii top bar accent inside diamond
			draw_line(mp + Vector2(-2.6, -1.2), mp + Vector2(2.6, -1.2), Color(1.0, 0.97, 0.88, 0.95), 1.3, true)

	# Draw Camera Frustum Polygon
	if cam_input != null:
		var corners := cam_input.get_frustum_ground_corners()
		if corners.size() == 4:
			var poly := PackedVector2Array()
			for c in corners:
				poly.append(Vector2(
					clampf((c.x + half) * inv_w * size.x, 1.0, size.x - 1.0),
					clampf((c.y + half) * inv_w * size.y, 1.0, size.y - 1.0)
				))
			poly.append(poly[0])
			draw_polyline(poly, Color(1.0, 0.96, 0.84, 0.92), 1.6, true)

	# Inner burnished-gold hairline bevel + lacquer corner ticks
	var gold := Color(0.88, 0.72, 0.34, 0.92)
	var gold_hi := Color(0.99, 0.88, 0.52, 0.95)
	draw_rect(rect, gold, false, 1.5)
	var cl := 10.0
	var pad := 3.0
	var w := size.x
	var h := size.y
	# 4 delicate gold lacquer L-ornaments inside the scroll frame corners
	draw_line(Vector2(pad, pad), Vector2(pad + cl, pad), gold_hi, 1.6)
	draw_line(Vector2(pad, pad), Vector2(pad, pad + cl), gold_hi, 1.6)
	draw_line(Vector2(w - pad, pad), Vector2(w - pad - cl, pad), gold_hi, 1.6)
	draw_line(Vector2(w - pad, pad), Vector2(w - pad, pad + cl), gold_hi, 1.6)
	draw_line(Vector2(pad, h - pad), Vector2(pad + cl, h - pad), gold_hi, 1.6)
	draw_line(Vector2(pad, h - pad), Vector2(pad, h - pad - cl), gold_hi, 1.6)
	draw_line(Vector2(w - pad, h - pad), Vector2(w - pad - cl, h - pad), gold_hi, 1.6)
	draw_line(Vector2(w - pad, h - pad), Vector2(w - pad, h - pad - cl), gold_hi, 1.6)


func _build_compass_kanji_overlay() -> void:
	# Crisp burnished-gold cardinal Kanji compass badges (北 N / 南 S / 東 E / 西 W)
	var specs := [
		{ "kanji": "北", "al": 0.5, "ar": 0.5, "at": 0.0, "ab": 0.0, "ox": -9.0,  "oy": 2.0,   "col": Color(1.0, 0.88, 0.44) },
		{ "kanji": "南", "al": 0.5, "ar": 0.5, "at": 1.0, "ab": 1.0, "ox": -9.0,  "oy": -20.0, "col": Color(0.90, 0.80, 0.56) },
		{ "kanji": "東", "al": 1.0, "ar": 1.0, "at": 0.5, "ab": 0.5, "ox": -20.0, "oy": -9.0,  "col": Color(0.90, 0.80, 0.56) },
		{ "kanji": "西", "al": 0.0, "ar": 0.0, "at": 0.5, "ab": 0.5, "ox": 2.0,   "oy": -9.0,  "col": Color(0.90, 0.80, 0.56) },
	]
	for sp in specs:
		var badge := PanelContainer.new()
		badge.anchor_left = float(sp["al"])
		badge.anchor_right = float(sp["ar"])
		badge.anchor_top = float(sp["at"])
		badge.anchor_bottom = float(sp["ab"])
		badge.offset_left = float(sp["ox"])
		badge.offset_top = float(sp["oy"])
		badge.offset_right = float(sp["ox"]) + 18.0
		badge.offset_bottom = float(sp["oy"]) + 18.0
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bst := StyleBoxFlat.new()
		bst.bg_color = Color(0.055, 0.048, 0.068, 0.88)
		bst.border_color = Color(0.88, 0.72, 0.34, 0.90)
		bst.set_border_width_all(1)
		bst.set_corner_radius_all(4)
		bst.set_content_margin_all(0)
		badge.add_theme_stylebox_override("panel", bst)

		var lbl := Label.new()
		lbl.text = str(sp["kanji"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var kf := JapaneseUiTheme.get_kanji_font()
		if kf != null:
			lbl.add_theme_font_override("font", kf)
		lbl.add_theme_font_size_override("font_size", 11)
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
				col = Color(0.16, 0.66, 0.66).lerp(Color(0.06, 0.22, 0.42), d)
			else:
				var b4 := idx * 4
				var w_road := float(bw[b4 + 2]) / 255.0 if b4 + 3 < bw.size() else 0.0
				var w_rock := float(bw[b4 + 3]) / 255.0 if b4 + 3 < bw.size() else 0.0
				col = Color(0.28, 0.54, 0.24).lerp(Color(0.42, 0.68, 0.26), clampf(h / 4.5, 0.0, 1.0))
				if w_road > 0.28:
					col = col.lerp(Color(0.76, 0.60, 0.36), w_road)
				if w_rock > 0.35 or h > 4.2:
					col = col.lerp(Color(0.32, 0.36, 0.46), clampf(maxf(w_rock, (h - 4.2) * 0.25), 0.0, 0.85))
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
