extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Interactive 4K Showcase & Benchmark Arena
# Features:
#   - Sculpted valley terrain patch (140x140m) using terrain_4k_pom.gdshader
#   - Flowing Hokusai 4K river with refraction, absorption & dynamic ripple rings
#   - Procedural Torii Gate, Stone Lanterns (OmniLight3D), Showcase Pedestals
#   - Dynamic 4-phase Time of Day (Dawn / Day / Sunset / Night) [T]
#   - SDFGI + Volumetric Fog + 4096px 4-cascade DirectionalLight3D
#   - Full-screen Sobel Ink Post-Process Quad on Camera3D [I]
#   - 4 Graphics Quality Presets (Low / Medium / High / Ultra 4K) [F2]
#   - RTS Orbit/Pan/Zoom Camera (4m close-up portrait -> 90m tactical sky view)
#   - Auto-spawns every .tscn prefab found in res://assets/scenes/ in tidy rows
#   - Synchronized Animation Clip cycling across all spawned models [Space / N]
#   - Live FPS / Frame Time / Draw Calls / Primitives / VRAM HUD [F1 / F3]
# =============================================================================

const SHADER_MASTER := "res://shaders/okami_comic_master.gdshader"
const SHADER_HULL := "res://shaders/hero_hull_outline.gdshader"
const SHADER_SOBEL := "res://shaders/sobel_ink_post.gdshader"
const SHADER_WATER := "res://shaders/hokusai_water_4k.gdshader"
const SHADER_TERRAIN := "res://shaders/terrain_4k_pom.gdshader"

const SCENES_SCAN_DIR := "res://assets/scenes"
const TERRAIN_SIZE := 140.0
const TERRAIN_RES := 96
const WATER_LEVEL := 0.0

enum TimePhase { DAY, SUNSET, NIGHT, DAWN }
enum QualityPreset { LOW, MEDIUM, HIGH, ULTRA_4K }

const PHASE_NAMES := ["Day (Sunlit Shinshu)", "Sunset (Crimson Edo)", "Night (Moonlit Lanterns)", "Dawn (Misty Sakura)"]
const PRESET_NAMES := ["Low (1080p FSR2)", "Medium (1440p)", "High (4K FSR2 + SDFGI)", "Ultra 4K Masterpiece"]

# Core scene nodes
var _world_env: WorldEnvironment
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _camera: Camera3D
var _sobel_quad: MeshInstance3D
var _sobel_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _terrain_mat: ShaderMaterial
var _lantern_lights: Array[OmniLight3D] = []
var _lantern_mats: Array[ShaderMaterial] = []
var _showcase_root: Node3D
var _placeholder_turntable: Node3D
var _sakura_particles: GPUParticles3D

# Camera RTS state
var _cam_target: Vector3 = Vector3(0.0, 1.4, 2.0)
var _cam_yaw: float = 0.42
var _cam_pitch: float = 0.56 # radians down from horizontal
var _cam_dist: float = 28.0
var _dragging_orbit: bool = false
var _dragging_pan: bool = false

# Simulation / animation / ripple state
var _time_phase: int = TimePhase.DAY
var _quality_preset: int = QualityPreset.HIGH
var _ink_enabled: bool = true
var _sim_time: float = 0.0
var _ripple_timer: float = 0.0
var _ripple_cursor: int = 0
var _ripples: Array[Vector4] = []

# Spawned prefabs & animation cycling
var _spawned_prefab_count: int = 0
var _anim_players: Array[AnimationPlayer] = []
var _all_anim_names: Array[String] = []
var _current_anim_idx: int = 0

# HUD elements
var _hud_layer: CanvasLayer
var _perf_panel: PanelContainer
var _perf_label: Label
var _info_label: Label
var _hud_visible: bool = true
var _perf_visible: bool = true
var _hud_accum: float = 0.0


func _ready() -> void:
	_ripples.resize(16)
	for i in range(16):
		_ripples[i] = Vector4(0.0, 0.0, -99.0, 0.0)

	_build_lighting_and_environment()
	_build_camera_and_sobel()
	_build_valley_terrain()
	_build_hokusai_river()
	_build_landmark_stage()
	_build_sakura_petals()
	_spawn_all_prefabs()
	_build_hud()

	_apply_time_of_day(_time_phase)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		_quality_preset = int(gs.graphics_preset)
		if gs.has_signal("graphics_preset_changed"):
			gs.graphics_preset_changed.connect(func(p: int) -> void:
				_quality_preset = p
				_apply_quality_preset(_quality_preset)
				_refresh_hud()
			)
	_apply_quality_preset(_quality_preset)
	_update_camera_transform()


func _process(delta: float) -> void:
	_sim_time += delta
	_handle_camera_keyboard(delta)
	_update_water_ripples(delta)

	if _placeholder_turntable != null:
		_placeholder_turntable.rotate_y(delta * 0.45)

	_hud_accum += delta
	if _hud_accum >= 0.2:
		_hud_accum = 0.0
		_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_dist = clampf(_cam_dist * 0.88, 4.0, 90.0)
			_update_camera_transform()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_dist = clampf(_cam_dist * 1.14, 4.0, 90.0)
			_update_camera_transform()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_pan = mb.pressed
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			_cam_yaw -= mm.relative.x * 0.006
			_cam_pitch = clampf(_cam_pitch + mm.relative.y * 0.005, 0.14, 1.32)
			_update_camera_transform()
		elif _dragging_pan:
			var speed := _cam_dist * 0.0022
			var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
			var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
			_cam_target -= right * mm.relative.x * speed
			_cam_target += fwd * mm.relative.y * speed
			_clamp_camera_target()
			_update_camera_transform()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if Input.is_action_just_pressed("cycle_time") or k == KEY_T:
			_time_phase = (_time_phase + 1) % 4
			_apply_time_of_day(_time_phase)
			_refresh_hud()
		elif k == KEY_F2:
			_quality_preset = (_quality_preset + 1) % 4
			var gs := get_node_or_null("/root/GameSettings")
			if gs != null:
				gs.set_graphics_preset(_quality_preset)
			else:
				_apply_quality_preset(_quality_preset)
			_refresh_hud()
		elif k == KEY_ESCAPE:
			if ResourceLoader.exists("res://scenes/main_menu.tscn"):
				get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		elif Input.is_action_just_pressed("toggle_hud") or k == KEY_F1:
			_hud_visible = not _hud_visible
			if _hud_layer != null:
				_hud_layer.visible = _hud_visible
		elif Input.is_action_just_pressed("toggle_perf") or k == KEY_F3:
			_perf_visible = not _perf_visible
			if _perf_panel != null:
				_perf_panel.visible = _perf_visible
		elif k == KEY_I:
			_ink_enabled = not _ink_enabled
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
			_refresh_hud()
		elif k == KEY_SPACE or k == KEY_N:
			_cycle_animations()
		elif Input.is_action_just_pressed("cam_reset") or k == KEY_HOME:
			_cam_target = Vector3(0.0, 1.4, 2.0)
			_cam_yaw = 0.42
			_cam_pitch = 0.56
			_cam_dist = 28.0
			_update_camera_transform()


func _handle_camera_keyboard(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_action_pressed("cam_forward") or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y += 1.0
	if Input.is_action_pressed("cam_back") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y -= 1.0
	if Input.is_action_pressed("cam_left") or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_action_pressed("cam_right") or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0

	var changed := false
	if move.length_squared() > 0.001:
		move = move.normalized()
		var pan_speed := clampf(_cam_dist * 0.95, 8.0, 60.0) * delta
		var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
		var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
		_cam_target += (right * move.x + fwd * move.y) * pan_speed
		_clamp_camera_target()
		changed = true

	if Input.is_action_pressed("cam_orbit_left") or Input.is_key_pressed(KEY_Q):
		_cam_yaw += 1.35 * delta
		changed = true
	if Input.is_action_pressed("cam_orbit_right") or Input.is_key_pressed(KEY_E):
		_cam_yaw -= 1.35 * delta
		changed = true

	if changed:
		_update_camera_transform()


func _clamp_camera_target() -> void:
	var lim := TERRAIN_SIZE * 0.42
	_cam_target.x = clampf(_cam_target.x, -lim, lim)
	_cam_target.z = clampf(_cam_target.z, -lim, lim)
	_cam_target.y = maxf(0.8, _sample_valley_height(_cam_target.x, _cam_target.z) + 1.0)


func _update_camera_transform() -> void:
	if _camera == null:
		return
	var horiz := cos(_cam_pitch) * _cam_dist
	var vert := sin(_cam_pitch) * _cam_dist
	var offset := Vector3(sin(_cam_yaw) * horiz, vert, cos(_cam_yaw) * horiz)
	_camera.position = _cam_target + offset
	_camera.look_at(_cam_target, Vector3.UP)


# =============================================================================
# 1. Lighting, Sky, SDFGI, Volumetric Fog & 4096px Cascaded Shadows
# =============================================================================

func _build_lighting_and_environment() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.24, 0.56, 0.88)
	_sky_mat.sky_horizon_color = Color(0.86, 0.88, 0.82)
	_sky_mat.ground_bottom_color = Color(0.18, 0.24, 0.16)
	_sky_mat.ground_horizon_color = Color(0.72, 0.74, 0.66)
	_sky_mat.sun_angle_max = 18.0

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.08
	_env.tonemap_white = 1.12

	_env.sdfgi_enabled = true
	_env.sdfgi_cascades = 4
	_env.sdfgi_min_cell_size = 0.25
	_env.sdfgi_bounce_feedback = 0.65
	_env.sdfgi_use_occlusion = true

	_env.ssao_enabled = true
	_env.ssao_radius = 1.2
	_env.ssao_intensity = 1.4
	_env.ssil_enabled = true
	_env.ssil_intensity = 0.85

	_env.glow_enabled = true
	_env.glow_intensity = 0.55
	_env.glow_bloom = 0.18
	_env.glow_hdr_threshold = 1.05

	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_density = 0.0045
	_env.volumetric_fog_albedo = Color(0.95, 0.90, 0.80)
	_env.volumetric_fog_anisotropy = 0.65
	_env.volumetric_fog_length = 140.0

	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.20
	_env.adjustment_contrast = 1.06

	_world_env = WorldEnvironment.new()
	_world_env.name = "ArenaEnvironment"
	_world_env.environment = _env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "SunDirectionalLight"
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_split_1 = 0.08
	_sun.directional_shadow_split_2 = 0.22
	_sun.directional_shadow_split_3 = 0.52
	_sun.directional_shadow_blend_splits = true
	_sun.directional_shadow_max_distance = 180.0
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.4
	_sun.light_volumetric_fog_energy = 1.8
	add_child(_sun)

	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "SkyBounceFillLight"
	_fill_light.shadow_enabled = false
	_fill_light.light_energy = 0.35
	_fill_light.rotation_degrees = Vector3(-35.0, -145.0, 0.0)
	add_child(_fill_light)


func _build_camera_and_sobel() -> void:
	_camera = Camera3D.new()
	_camera.name = "ArenaCamera"
	_camera.fov = 46.0
	_camera.near = 0.2
	_camera.far = 420.0
	add_child(_camera)

	var sobel_shader := load(SHADER_SOBEL) as Shader
	if sobel_shader != null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		quad.flip_faces = true
		_sobel_mat = ShaderMaterial.new()
		_sobel_mat.shader = sobel_shader
		_sobel_mat.set_shader_parameter("enable_ink_pass", true)
		_sobel_mat.set_shader_parameter("outline_thickness", 1.65)
		_sobel_mat.set_shader_parameter("fade_start", 88.0)
		_sobel_mat.set_shader_parameter("fade_end", 145.0)

		_sobel_quad = MeshInstance3D.new()
		_sobel_quad.name = "SobelInkPostQuad"
		_sobel_quad.mesh = quad
		_sobel_quad.material_override = _sobel_mat
		_sobel_quad.extra_cull_margin = 16384.0
		_sobel_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_camera.add_child(_sobel_quad)


# =============================================================================
# 2. Sculpted Valley Terrain Patch (terrain_4k_pom.gdshader) + Hokusai River
# =============================================================================

func _sample_river_center_z(x: float) -> float:
	return -14.5 + sin(x * 0.052) * 7.5 + cos(x * 0.028) * 3.0


func _sample_valley_height(x: float, z: float) -> float:
	var river_z := _sample_river_center_z(x)
	var dist_river := absf(z - river_z)

	# Carved river channel (-2.0m at thalweg, smoothly rising onto banks)
	var river_cut := 0.0
	if dist_river < 11.0:
		var t := clampf(dist_river / 11.0, 0.0, 1.0)
		var smooth_t := t * t * (3.0 - 2.0 * t)
		river_cut = lerpf(-2.2, 0.0, smooth_t)

	# Shallow ford crossing near x = 0 so units & torii bridge stand cleanly
	var ford_dist := absf(x)
	if ford_dist < 5.5 and dist_river < 9.5:
		var ford_w := 1.0 - clampf(ford_dist / 5.5, 0.0, 1.0)
		river_cut = lerpf(river_cut, -0.35, ford_w * 0.65)

	# Flat showcase plaza terrace around z in [-2 .. +26], x in [-34 .. +34]
	var plaza_dist := Vector2(maxf(0.0, absf(x) - 28.0), maxf(0.0, absf(z - 12.0) - 16.0)).length()
	var plaza_blend := clampf(plaza_dist / 16.0, 0.0, 1.0)

	# Rolling Japanese valley hills & perimeter terraced cliffs
	var undulation := sin(x * 0.06) * cos(z * 0.055) * 1.4 + sin((x + z) * 0.09) * 0.55
	var rim_r := Vector2(x, z).length()
	var rim_cliff := pow(clampf((rim_r - 36.0) / 34.0, 0.0, 1.0), 1.85) * 9.2

	var land_h := lerpf(0.95, 1.15 + undulation + rim_cliff, plaza_blend)
	return land_h + river_cut


func _build_valley_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half := TERRAIN_SIZE * 0.5
	var step := TERRAIN_SIZE / float(TERRAIN_RES)

	# Precompute grid heights & normals
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var row_stride := TERRAIN_RES + 1
	verts.resize(row_stride * row_stride)
	uvs.resize(row_stride * row_stride)

	for iz in range(row_stride):
		var z := -half + float(iz) * step
		for ix in range(row_stride):
			var x := -half + float(ix) * step
			var y := _sample_valley_height(x, z)
			var idx := iz * row_stride + ix
			verts[idx] = Vector3(x, y, z)
			uvs[idx] = Vector2(float(ix) / float(TERRAIN_RES), float(iz) / float(TERRAIN_RES))

	for iz in range(TERRAIN_RES):
		for ix in range(TERRAIN_RES):
			var i00 := iz * row_stride + ix
			var i10 := i00 + 1
			var i01 := i00 + row_stride
			var i11 := i01 + 1

			st.set_uv(uvs[i00]); st.add_vertex(verts[i00])
			st.set_uv(uvs[i10]); st.add_vertex(verts[i10])
			st.set_uv(uvs[i01]); st.add_vertex(verts[i01])

			st.set_uv(uvs[i10]); st.add_vertex(verts[i10])
			st.set_uv(uvs[i11]); st.add_vertex(verts[i11])
			st.set_uv(uvs[i01]); st.add_vertex(verts[i01])

	st.generate_normals()
	st.generate_tangents()
	var terrain_mesh := st.commit()

	# Generate RGBA splat_map matching TerrainRenderer.ts (R=grass, G=mud, B=road, A=rock/sand)
	var splat_res := 128
	var img := Image.create(splat_res, splat_res, false, Image.FORMAT_RGBA8)
	for py in range(splat_res):
		var z := -half + (float(py) + 0.5) / float(splat_res) * TERRAIN_SIZE
		for px in range(splat_res):
			var x := -half + (float(px) + 0.5) / float(splat_res) * TERRAIN_SIZE
			var h := _sample_valley_height(x, z)
			var river_d := absf(z - _sample_river_center_z(x))

			# Temple road crossing north-south over the ford + central showcase avenue
			var road_ns := absf(x - sin(z * 0.04) * 2.2)
			var road_ew := absf(z - 10.0)
			var w_road := 0.0
			if h > WATER_LEVEL + 0.08:
				w_road = maxf(
					1.0 - smoothstep(2.2, 4.2, road_ns),
					(1.0 - smoothstep(2.5, 4.6, road_ew)) * (1.0 - smoothstep(28.0, 36.0, absf(x)))
				)

			var w_sand_rock := 0.0
			if river_d < 9.5 or h < WATER_LEVEL + 0.75:
				w_sand_rock = clampf(1.0 - (river_d - 4.5) / 6.0, 0.0, 1.0)
			elif h > 3.6:
				w_sand_rock = clampf((h - 3.6) / 4.2, 0.0, 1.0)

			var w_mud := clampf(0.5 + 0.5 * sin(x * 0.11 + z * 0.08), 0.0, 1.0) * 0.35 * (1.0 - w_road)
			var w_grass := maxf(0.05, 1.0 - clampf(w_road + w_sand_rock + w_mud, 0.0, 0.96))

			var sum := w_grass + w_mud + w_road + w_sand_rock
			img.set_pixel(px, py, Color(w_grass / sum, w_mud / sum, w_road / sum, w_sand_rock / sum))

	var splat_tex := ImageTexture.create_from_image(img)

	var terrain_shader := load(SHADER_TERRAIN) as Shader
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = terrain_shader
	_terrain_mat.set_shader_parameter("use_splat_map", true)
	_terrain_mat.set_shader_parameter("splat_map", splat_tex)
	_terrain_mat.set_shader_parameter("use_fog_map", false)
	_terrain_mat.set_shader_parameter("world_size", TERRAIN_SIZE)
	_terrain_mat.set_shader_parameter("water_level", WATER_LEVEL)
	_terrain_mat.set_shader_parameter("enable_pom", true)
	_try_bind_terrain_4k_textures(_terrain_mat)

	var mi := MeshInstance3D.new()
	mi.name = "ValleyTerrain4K"
	mi.mesh = terrain_mesh
	mi.material_override = _terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _try_bind_terrain_4k_textures(mat: ShaderMaterial) -> void:
	var bound_any := false
	for layer: String in ["grass", "mud", "road", "rock", "sand"]:
		for map_type: String in ["albedo", "normal", "height"]:
			var path := "res://assets/textures_4k/terrain/%s_%s.png" % [layer, map_type]
			if ResourceLoader.exists(path):
				var tex := ResourceLoader.load(path)
				if tex != null:
					mat.set_shader_parameter("tex_%s_%s" % [layer, map_type], tex)
					bound_any = true
	if bound_any:
		mat.set_shader_parameter("use_layer_textures", true)


func _build_hokusai_river() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(TERRAIN_SIZE, 38.0)
	plane.subdivide_width = 72
	plane.subdivide_depth = 24

	var water_shader := load(SHADER_WATER) as Shader
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = water_shader
	_water_mat.set_shader_parameter("world_size", TERRAIN_SIZE)
	_water_mat.set_shader_parameter("use_fog_map", false)
	_water_mat.set_shader_parameter("flow_direction", Vector2(0.95, 0.28))

	var mi := MeshInstance3D.new()
	mi.name = "HokusaiRiver4K"
	mi.mesh = plane
	mi.position = Vector3(0.0, WATER_LEVEL, -14.5)
	mi.material_override = _water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _update_water_ripples(delta: float) -> void:
	if _water_mat == null:
		return
	_water_mat.set_shader_parameter("sim_time", _sim_time)

	_ripple_timer += delta
	if _ripple_timer >= 0.85:
		_ripple_timer = 0.0
		var rx := randf_range(-24.0, 24.0)
		var rz := _sample_river_center_z(rx) + randf_range(-3.2, 3.2)
		_ripples[_ripple_cursor] = Vector4(rx, rz, _sim_time, randf_range(0.65, 1.0))
		_ripple_cursor = (_ripple_cursor + 1) % 16
		_water_mat.set_shader_parameter("ripples", _ripples)


# =============================================================================
# 3. Procedural Torii Gate, Stone Lanterns (Toro), Showcase Pedestals & Sakura
# =============================================================================

func _make_comic_mat(albedo: Color, rough: float = 0.72, metal: float = 0.05, em: Color = Color.BLACK, em_str: float = 0.0, add_hull: bool = false, hull_mode: int = 0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_MASTER) as Shader
	mat.set_shader_parameter("albedo_tint", albedo)
	mat.set_shader_parameter("roughness_default", rough)
	mat.set_shader_parameter("metallic_default", metal)
	if em_str > 0.001:
		var white_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		white_img.fill(Color.WHITE)
		mat.set_shader_parameter("tex_emission", ImageTexture.create_from_image(white_img))
		mat.set_shader_parameter("emission_tint", em)
		mat.set_shader_parameter("emission_strength", em_str)
	if add_hull:
		var hm := ShaderMaterial.new()
		hm.shader = load(SHADER_HULL) as Shader
		hm.set_shader_parameter("highlight_mode", hull_mode)
		mat.next_pass = hm
	return mat


func _build_landmark_stage() -> void:
	var stage := Node3D.new()
	stage.name = "ProceduralLandmarks"
	add_child(stage)

	# 1. Iconic Vermilion Torii Gate framing the river ford (triggers colored SDFGI bounce!)
	var torii_z := _sample_river_center_z(0.0) + 10.5
	var torii_y := _sample_valley_height(0.0, torii_z)
	var torii := _create_torii_gate()
	torii.position = Vector3(0.0, torii_y, torii_z)
	stage.add_child(torii)

	# 2. Six Stone Lanterns (Toro) lining the shrine avenue with dynamic OmniLight3D
	var lantern_coords := [
		Vector2(-4.4, torii_z + 3.0),
		Vector2(4.4, torii_z + 3.0),
		Vector2(-5.5, 4.0),
		Vector2(5.5, 4.0),
		Vector2(-10.0, 14.0),
		Vector2(10.0, 14.0),
	]
	for idx in range(lantern_coords.size()):
		var p: Vector2 = lantern_coords[idx]
		var ly := _sample_valley_height(p.x, p.y)
		var lantern := _create_stone_lantern(idx)
		lantern.position = Vector3(p.x, ly, p.y)
		stage.add_child(lantern)

	# 3. Central Royal Pedestal Platform
	var ped_y := _sample_valley_height(0.0, 10.0)
	var ped_mesh := CylinderMesh.new()
	ped_mesh.top_radius = 4.2
	ped_mesh.bottom_radius = 4.8
	ped_mesh.height = 0.55
	ped_mesh.radial_segments = 16
	var ped_mi := MeshInstance3D.new()
	ped_mi.name = "HeroShowcasePedestal"
	ped_mi.mesh = ped_mesh
	ped_mi.material_override = _make_comic_mat(Color(0.36, 0.39, 0.46), 0.84, 0.05)
	ped_mi.position = Vector3(0.0, ped_y + 0.25, 10.0)
	stage.add_child(ped_mi)


func _create_torii_gate() -> Node3D:
	var root := Node3D.new()
	root.name = "ToriiGate4K"
	var vermilion := _make_comic_mat(Color(0.86, 0.14, 0.10), 0.42, 0.08, Color.BLACK, 0.0, true, 0)
	var black_lacquer := _make_comic_mat(Color(0.08, 0.07, 0.11), 0.30, 0.18)
	var gold_trim := _make_comic_mat(Color(0.95, 0.76, 0.22), 0.25, 0.78)

	for sx in [-2.6, 2.6]:
		var pillar := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.26
		cyl.bottom_radius = 0.32
		cyl.height = 6.2
		pillar.mesh = cyl
		pillar.material_override = vermilion
		pillar.position = Vector3(sx, 3.1, 0.0)
		root.add_child(pillar)

		var base := MeshInstance3D.new()
		var bcyl := CylinderMesh.new()
		bcyl.top_radius = 0.40
		bcyl.bottom_radius = 0.46
		bcyl.height = 0.75
		base.mesh = bcyl
		base.material_override = black_lacquer
		base.position = Vector3(sx, 0.37, 0.0)
		root.add_child(base)

	var kasagi := MeshInstance3D.new()
	var kbox := BoxMesh.new()
	kbox.size = Vector3(8.2, 0.46, 0.68)
	kasagi.mesh = kbox
	kasagi.material_override = black_lacquer
	kasagi.position = Vector3(0.0, 6.25, 0.0)
	root.add_child(kasagi)

	var shimaki := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(7.6, 0.34, 0.56)
	shimaki.mesh = sbox
	shimaki.material_override = vermilion
	shimaki.position = Vector3(0.0, 5.90, 0.0)
	root.add_child(shimaki)

	var nuki := MeshInstance3D.new()
	var nbox := BoxMesh.new()
	nbox.size = Vector3(6.8, 0.32, 0.32)
	nuki.mesh = nbox
	nuki.material_override = vermilion
	nuki.position = Vector3(0.0, 4.95, 0.0)
	root.add_child(nuki)

	var tablet := MeshInstance3D.new()
	var tbox := BoxMesh.new()
	tbox.size = Vector3(0.75, 0.98, 0.16)
	tablet.mesh = tbox
	tablet.material_override = gold_trim
	tablet.position = Vector3(0.0, 5.45, 0.0)
	root.add_child(tablet)

	return root


func _create_stone_lantern(idx: int) -> Node3D:
	var root := Node3D.new()
	root.name = "StoneLantern_%d" % idx
	var stone := _make_comic_mat(Color(0.46, 0.48, 0.54), 0.88, 0.04)
	var paper_glow := _make_comic_mat(Color(1.0, 0.88, 0.62), 0.65, 0.0, Color(1.0, 0.64, 0.24), 1.8)
	_lantern_mats.append(paper_glow)

	var post := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 0.20
	pcyl.bottom_radius = 0.32
	pcyl.height = 1.65
	post.mesh = pcyl
	post.material_override = stone
	post.position = Vector3(0.0, 0.82, 0.0)
	root.add_child(post)

	var fire_box := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(0.48, 0.56, 0.48)
	fire_box.mesh = fbox
	fire_box.material_override = paper_glow
	fire_box.position = Vector3(0.0, 1.92, 0.0)
	root.add_child(fire_box)

	var roof := MeshInstance3D.new()
	var rpyr := CylinderMesh.new()
	rpyr.top_radius = 0.08
	rpyr.bottom_radius = 0.68
	rpyr.height = 0.46
	rpyr.radial_segments = 4
	roof.mesh = rpyr
	roof.material_override = stone
	roof.position = Vector3(0.0, 2.40, 0.0)
	roof.rotation_degrees.y = 45.0
	root.add_child(roof)

	var omni := OmniLight3D.new()
	omni.name = "LanternGlow_%d" % idx
	omni.position = Vector3(0.0, 1.95, 0.0)
	omni.light_color = Color(1.0, 0.65, 0.28)
	omni.omni_range = 14.0
	omni.omni_attenuation = 1.35
	omni.shadow_enabled = idx < 4
	root.add_child(omni)
	_lantern_lights.append(omni)

	return root


func _build_sakura_petals() -> void:
	_sakura_particles = GPUParticles3D.new()
	_sakura_particles.name = "SakuraPetals4K"
	_sakura_particles.amount = 1800
	_sakura_particles.lifetime = 8.5
	_sakura_particles.visibility_aabb = AABB(Vector3(-48, -4, -48), Vector3(96, 36, 96))
	_sakura_particles.position = Vector3(0.0, 18.0, 4.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(42.0, 6.0, 42.0)
	pmat.direction = Vector3(0.85, -0.45, 0.32)
	pmat.spread = 28.0
	pmat.initial_velocity_min = 1.4
	pmat.initial_velocity_max = 3.2
	pmat.gravity = Vector3(0.4, -1.1, 0.2)
	pmat.angular_velocity_min = -140.0
	pmat.angular_velocity_max = 140.0
	pmat.scale_min = 0.65
	pmat.scale_max = 1.35
	pmat.color = Color(1.0, 0.76, 0.86)
	_sakura_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.24)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var smat := ShaderMaterial.new()
		smat.shader = petal_sh
		quad.material = smat
	else:
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		dmat.albedo_color = Color(1.0, 0.78, 0.87)
		quad.material = dmat
	_sakura_particles.draw_pass_1 = quad
	add_child(_sakura_particles)


# =============================================================================
# 4. Auto-Spawner for ALL res://assets/scenes/**/*.tscn Prefabs
# =============================================================================

func _spawn_all_prefabs() -> void:
	_showcase_root = Node3D.new()
	_showcase_root.name = "AutoSpawnedPrefabs"
	add_child(_showcase_root)

	var categories := [
		{ "dir": "res://assets/scenes/heroes", "z": 10.0, "spacing": 6.0 },
		{ "dir": "res://assets/scenes/demons", "z": 16.5, "spacing": 5.5 },
		{ "dir": "res://assets/scenes/units", "z": 22.5, "spacing": 3.8 },
		{ "dir": "res://assets/scenes/buildings", "z": 31.0, "spacing": 9.5 },
		{ "dir": "res://assets/scenes/nature_props", "z": 3.0, "spacing": 5.2 },
	]

	for cat in categories:
		var files: Array[String] = []
		_collect_tscn(cat["dir"], files)
		files.sort()
		if files.is_empty():
			continue

		var count := files.size()
		var spacing: float = cat["spacing"]
		var row_z: float = cat["z"]
		var start_x := -float(count - 1) * spacing * 0.5

		for i in range(count):
			var path: String = files[i]
			var packed := ResourceLoader.load(path) as PackedScene
			if packed == null:
				continue
			var inst := packed.instantiate()
			if not (inst is Node3D):
				inst.free()
				continue

			var n3d := inst as Node3D
			var px := start_x + float(i) * spacing
			var py := _sample_valley_height(px, row_z)
			n3d.position = Vector3(px, py, row_z)
			_showcase_root.add_child(n3d)
			_spawned_prefab_count += 1

			# Add crisp floating nameplate
			var lbl := Label3D.new()
			lbl.text = path.get_file().get_basename()
			lbl.position = Vector3(0.0, 3.8, 0.0)
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.font_size = 36
			lbl.outline_size = 10
			lbl.modulate = Color(1.0, 0.94, 0.78)
			n3d.add_child(lbl)

			_register_anim_players(n3d)

	# If no Blender .tscn prefabs exist yet, display a stylized Amaterasu Solar Crest sculpture on the pedestal
	if _spawned_prefab_count == 0:
		_build_placeholder_showcase_monument()


func _build_placeholder_showcase_monument() -> void:
	_placeholder_turntable = Node3D.new()
	_placeholder_turntable.name = "AmaterasuShaderShowcase"
	var py := _sample_valley_height(0.0, 10.0)
	_placeholder_turntable.position = Vector3(0.0, py + 0.55, 10.0)
	_showcase_root.add_child(_placeholder_turntable)

	# Armor orb (with selected_ally gold hull outline), crimson demon orb, solar torus
	var core := MeshInstance3D.new()
	var csph := SphereMesh.new()
	csph.radius = 1.05
	csph.height = 2.1
	core.mesh = csph
	core.material_override = _make_comic_mat(Color(0.22, 0.42, 0.82), 0.34, 0.45, Color.BLACK, 0.0, true, 1)
	core.position = Vector3(0.0, 1.85, 0.0)
	_placeholder_turntable.add_child(core)

	var halo := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.55
	torus.outer_radius = 1.82
	halo.mesh = torus
	halo.material_override = _make_comic_mat(Color(1.0, 0.80, 0.24), 0.25, 0.82, Color(1.0, 0.76, 0.22), 1.4, true, 0)
	halo.position = Vector3(0.0, 1.85, 0.0)
	halo.rotation_degrees = Vector3(72.0, 0.0, 14.0)
	_placeholder_turntable.add_child(halo)

	var demon_orb := MeshInstance3D.new()
	var dsph := SphereMesh.new()
	dsph.radius = 0.58
	dsph.height = 1.16
	demon_orb.mesh = dsph
	var dmat := _make_comic_mat(Color(0.88, 0.20, 0.20), 0.45, 0.25, Color.BLACK, 0.0, true, 2)
	dmat.set_shader_parameter("crimson_demon_copy", true)
	demon_orb.material_override = dmat
	demon_orb.position = Vector3(2.4, 1.4, 0.0)
	_placeholder_turntable.add_child(demon_orb)

	var foliage_orb := MeshInstance3D.new()
	var fsph := SphereMesh.new()
	fsph.radius = 0.62
	fsph.height = 1.24
	foliage_orb.mesh = fsph
	var fmat := _make_comic_mat(Color(1.0, 0.72, 0.84), 0.78, 0.02)
	fmat.set_shader_parameter("wind_sway", true)
	fmat.set_shader_parameter("sss_strength", 0.65)
	fmat.set_shader_parameter("canopy_glow_strength", 0.28)
	foliage_orb.material_override = fmat
	foliage_orb.position = Vector3(-2.4, 1.4, 0.0)
	_placeholder_turntable.add_child(foliage_orb)


func _register_anim_players(node: Node) -> void:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is AnimationPlayer:
			var ap := cur as AnimationPlayer
			_anim_players.append(ap)
			for an in ap.get_animation_list():
				if an != "RESET" and not _all_anim_names.has(an):
					_all_anim_names.append(an)
		for c in cur.get_children():
			stack.append(c)


func _cycle_animations() -> void:
	if _all_anim_names.is_empty():
		return
	_current_anim_idx = (_current_anim_idx + 1) % _all_anim_names.size()
	var clip: String = _all_anim_names[_current_anim_idx]
	for ap in _anim_players:
		if is_instance_valid(ap) and ap.has_animation(clip):
			ap.play(clip)
	_refresh_hud()


func _collect_tscn(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item := dir.get_next()
	while not item.is_empty():
		if not item.begins_with("."):
			var full := dir_path.path_join(item)
			if dir.current_is_dir():
				_collect_tscn(full, out)
			elif item.to_lower().ends_with(".tscn"):
				out.append(full)
		item = dir.get_next()
	dir.list_dir_end()


# =============================================================================
# 5. Time-of-Day Presets (Dawn / Day / Sunset / Night) & Graphics Presets
# =============================================================================

func _apply_time_of_day(phase: int) -> void:
	var lantern_energy := 0.0
	var lantern_em := 0.8

	match phase:
		TimePhase.DAY:
			_sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
			_sun.light_color = Color(1.0, 0.93, 0.76)
			_sun.light_energy = 2.45
			_fill_light.light_color = Color(0.60, 0.77, 0.96)
			_fill_light.light_energy = 0.42
			_sky_mat.sky_top_color = Color(0.22, 0.56, 0.90)
			_sky_mat.sky_horizon_color = Color(0.88, 0.90, 0.84)
			_env.volumetric_fog_albedo = Color(0.96, 0.92, 0.82)
			_env.volumetric_fog_density = 0.0038
			_env.tonemap_exposure = 1.08
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.32, 0.62, 0.86))
			lantern_energy = 0.25
			lantern_em = 0.9
		TimePhase.SUNSET:
			_sun.rotation_degrees = Vector3(-24.0, -64.0, 0.0)
			_sun.light_color = Color(1.0, 0.48, 0.24)
			_sun.light_energy = 2.25
			_fill_light.light_color = Color(0.76, 0.52, 0.68)
			_fill_light.light_energy = 0.36
			_sky_mat.sky_top_color = Color(0.30, 0.22, 0.48)
			_sky_mat.sky_horizon_color = Color(0.98, 0.52, 0.28)
			_env.volumetric_fog_albedo = Color(0.98, 0.62, 0.42)
			_env.volumetric_fog_density = 0.0068
			_env.tonemap_exposure = 1.06
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.90, 0.48, 0.34))
			lantern_energy = 2.6
			lantern_em = 2.8
		TimePhase.NIGHT:
			_sun.rotation_degrees = Vector3(-48.0, 42.0, 0.0)
			_sun.light_color = Color(0.56, 0.72, 0.98)
			_sun.light_energy = 0.85
			_fill_light.light_color = Color(0.24, 0.34, 0.58)
			_fill_light.light_energy = 0.26
			_sky_mat.sky_top_color = Color(0.05, 0.08, 0.18)
			_sky_mat.sky_horizon_color = Color(0.14, 0.20, 0.36)
			_env.volumetric_fog_albedo = Color(0.22, 0.30, 0.52)
			_env.volumetric_fog_density = 0.0075
			_env.tonemap_exposure = 1.15
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.16, 0.28, 0.52))
			lantern_energy = 4.6
			lantern_em = 4.5
		TimePhase.DAWN:
			_sun.rotation_degrees = Vector3(-28.0, 62.0, 0.0)
			_sun.light_color = Color(1.0, 0.68, 0.48)
			_sun.light_energy = 2.05
			_fill_light.light_color = Color(0.92, 0.72, 0.66)
			_fill_light.light_energy = 0.38
			_sky_mat.sky_top_color = Color(0.42, 0.52, 0.78)
			_sky_mat.sky_horizon_color = Color(1.0, 0.76, 0.68)
			_env.volumetric_fog_albedo = Color(1.0, 0.84, 0.76)
			_env.volumetric_fog_density = 0.0072
			_env.tonemap_exposure = 1.06
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.86, 0.68, 0.72))
			lantern_energy = 1.4
			lantern_em = 1.8

	for omni in _lantern_lights:
		if is_instance_valid(omni):
			omni.light_energy = lantern_energy
	for lmat in _lantern_mats:
		if lmat != null:
			lmat.set_shader_parameter("emission_strength", lantern_em)


func _apply_quality_preset(preset: int) -> void:
	var vp := get_viewport()
	if vp == null or _env == null:
		return

	match preset:
		QualityPreset.LOW:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.59
			vp.msaa_3d = Viewport.MSAA_DISABLED
			_env.sdfgi_enabled = false
			_env.ssil_enabled = false
			_env.ssao_enabled = false
			_env.volumetric_fog_enabled = false
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", false)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", false)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 0.25
		QualityPreset.MEDIUM:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.77
			vp.msaa_3d = Viewport.MSAA_2X
			_env.sdfgi_enabled = false
			_env.ssil_enabled = true
			_env.ssao_enabled = true
			_env.volumetric_fog_enabled = false
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", true)
				_terrain_mat.set_shader_parameter("pom_steps", 6)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 0.55
		QualityPreset.HIGH:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.85
			vp.msaa_3d = Viewport.MSAA_2X
			_env.sdfgi_enabled = true
			_env.ssil_enabled = true
			_env.ssao_enabled = true
			_env.volumetric_fog_enabled = true
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", true)
				_terrain_mat.set_shader_parameter("pom_steps", 8)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 0.85
		QualityPreset.ULTRA_4K:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			_env.sdfgi_enabled = true
			_env.ssil_enabled = true
			_env.ssao_enabled = true
			_env.volumetric_fog_enabled = true
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", true)
				_terrain_mat.set_shader_parameter("pom_steps", 12)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 1.0


# =============================================================================
# 6. Live Performance & Showcase Controls HUD
# =============================================================================

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "ArenaHUD"
	add_child(_hud_layer)

	# Top-left Performance Telemetry Panel
	_perf_panel = PanelContainer.new()
	_perf_panel.position = Vector2(18.0, 18.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.09, 0.82)
	style.border_color = Color(0.88, 0.72, 0.34, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	_perf_panel.add_theme_stylebox_override("panel", style)
	_hud_layer.add_child(_perf_panel)

	_perf_label = Label.new()
	_perf_label.add_theme_font_size_override("font_size", 15)
	_perf_label.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	_perf_panel.add_child(_perf_label)

	# Bottom-left Keybinds & Showcase Status
	var info_panel := PanelContainer.new()
	info_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info_panel.position = Vector2(18.0, -118.0)
	info_panel.add_theme_stylebox_override("panel", style.duplicate())
	_hud_layer.add_child(info_panel)

	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 14)
	_info_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.65))
	info_panel.add_child(_info_label)

	_refresh_hud()


func _refresh_hud() -> void:
	if _perf_label == null or _info_label == null:
		return

	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
	var vp_size := get_viewport().get_visible_rect().size

	_perf_label.text = (
		"KAMI NO KUNI 4K — TEST ARENA (Forward+)\n" +
		"FPS: %.0f (%.2f ms) | Draw Calls: %d | Prims: %d\n" +
		"VRAM: %.1f MB | Viewport: %dx%d | Zoom: %.1fm\n" +
		"Time: %s | Preset: %s | Sobel Ink: %s"
	) % [
		fps, frame_ms, draw_calls, prims,
		vram_mb, int(vp_size.x), int(vp_size.y), _cam_dist,
		PHASE_NAMES[_time_phase], PRESET_NAMES[_quality_preset],
		"ON" if _ink_enabled else "OFF"
	]

	var anim_text: String = _all_anim_names[_current_anim_idx] if not _all_anim_names.is_empty() else "None (awaiting .tscn prefabs)"
	_info_label.text = (
		"Prefabs Spawned: %d | Active Anim: %s\n" +
		"[WASD/Arrows] Pan  [Q/E or RMB] Orbit  [Wheel] Zoom 4-90m  [Home] Reset\n" +
		"[T] Time-of-Day  [F2] Quality Preset  [I] Sobel Ink  [Space/N] Next Anim  [F1/F3] HUD"
	) % [_spawned_prefab_count, anim_text]
