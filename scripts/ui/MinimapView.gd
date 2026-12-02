extends Control
class_name MinimapView

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — GPU-Accelerated 200x200 Ukiyo-e Minimap
# Zero per-pixel GDScript fog loop: uploads raw L8 fog bytes directly to a GPU
# CanvasItem ShaderMaterial (< 0.05 ms per fog update!) behind unit/frustum draw.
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


func setup(p_world: WorldController, p_cam: RtsCameraInput) -> void:
	world = p_world
	cam_input = p_cam
	custom_minimum_size = Vector2(228.0, 228.0)

	_build_base_terrain_image()
	_build_gpu_fog_layer()
	_refresh_fog_texture()


func _process(delta: float) -> void:
	if world == null:
		return
	var fog_ver: int = int(world.latest_snapshot.get("fog_version", -1))
	if fog_ver != _last_fog_ver:
		_last_fog_ver = fog_ver
		_refresh_fog_texture()
	_redraw_accum += delta
	if _redraw_accum >= 0.08:
		_redraw_accum = 0.0
		queue_redraw()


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

	# Draw Units (dots)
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
		var is_hero := k == 15 or k == 16 or k == 17
		var col := Color(1.0, 0.90, 0.30) if (is_hero and team == world.local_team) else world.get_team_color(team)
		var r := 2.8 if is_hero else 1.7
		draw_rect(Rect2(mp - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), col, true)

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

	# Gold lacquer border
	draw_rect(rect, Color(0.86, 0.68, 0.28, 0.95), false, 2.0)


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
