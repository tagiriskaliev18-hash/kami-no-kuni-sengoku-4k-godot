extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Interactive 3D Model & Animation Gallery
# Features:
#   - Sculpted valley terrain patch (140x140m) using terrain_4k_pom.gdshader
#   - Flowing Hokusai 4K river with refraction, absorption & dynamic ripple rings
#   - Procedural Torii Gate, Stone Lanterns (OmniLight3D), Showcase Pedestals
#   - Dynamic 4-phase Time of Day (Dawn / Day / Sunset / Night) [T]
#   - SDFGI + Volumetric Fog + 4096px 4-cascade DirectionalLight3D
#   - Full-screen Sobel Ink Post-Process Quad on Camera3D [I]
#   - 4 Graphics Quality Presets (Low / Medium / High / Ultra 4K) [F2]
#   - Interactive Sumi-Lacquer & Gold Gallery Control Bar:
#       * 7 Category Filters (Все 66 / Герои / Демоны / Кланы / Воины / Здания / Ёкаи)
#       * Smooth 3/4 Portrait Focus Orbit (8m-14m) with [< Предыдущая] / [Следующая >]
#       * Clickable Animation Trigger Bar for every clip on the focused model
#       * Live Mesh, SpringBone & Animation clip telemetry + runtime Wind Physics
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

const PHASE_NAMES := [
	"День (Синсю)",
	"Закат (Багряный Эдо)",
	"Ночь (Фонари Кагура)",
	"Рассвет (Сакура)"
]
const PRESET_NAMES := [
	"Низкие",
	"Средние",
	"Высокие",
	"Ультра"
]

const CANONICAL_ROW_MANIFEST := {
	"res://assets/scenes/heroes": [
		"res://assets/scenes/heroes/unit_hero_shiro.tscn",
		"res://assets/scenes/heroes/unit_hero_onijutsu.tscn",
		"res://assets/scenes/heroes/unit_hero_dzumamoto.tscn",
		"res://assets/scenes/heroes/unit_hero_tanzen.tscn",
		"res://assets/scenes/heroes/unit_hero_yukihime.tscn",
	],
	"res://assets/scenes/demons": [
		"res://assets/scenes/demons/demon_akuryo.tscn",
		"res://assets/scenes/demons/demon_jorogumo.tscn",
		"res://assets/scenes/demons/demon_ondeko.tscn",
		"res://assets/scenes/demons/demon_suuiba.tscn",
	],
	"res://assets/scenes/units": [
		"res://assets/scenes/units/unit_daimyo.tscn",
		"res://assets/scenes/units/unit_samurai.tscn",
		"res://assets/scenes/units/unit_ashigaru.tscn",
		"res://assets/scenes/units/unit_yumi.tscn",
		"res://assets/scenes/units/unit_cavalry.tscn",
		"res://assets/scenes/units/unit_shinobi.tscn",
		"res://assets/scenes/units/unit_sohei.tscn",
		"res://assets/scenes/units/unit_teppo.tscn",
		"res://assets/scenes/units/unit_ozutsu.tscn",
		"res://assets/scenes/units/unit_ram_bomb_cart.tscn",
		"res://assets/scenes/units/unit_villager.tscn",
		"res://assets/scenes/units/unit_terracotta_warrior.tscn",
		"res://assets/scenes/units/unit_oda_tanegashima.tscn",
		"res://assets/scenes/units/unit_takeda_akazonae.tscn",
		"res://assets/scenes/units/unit_tokugawa_hatamoto.tscn",
		"res://assets/scenes/units/unit_iga_jonin.tscn",
		"res://assets/scenes/units/unit_uesugi_yamabushi.tscn",
	],
	"res://assets/scenes/buildings": [
		"res://assets/scenes/buildings/bldg_jp_tc.tscn",
		"res://assets/scenes/buildings/bldg_jp_siege_workshop.tscn",
		"res://assets/scenes/buildings/bldg_jp_castle.tscn",
		"res://assets/scenes/buildings/bldg_jp_hero_altar.tscn",
		"res://assets/scenes/buildings/bldg_jp_demon_barracks.tscn",
		"res://assets/scenes/buildings/bldg_jp_dojo.tscn",
		"res://assets/scenes/buildings/bldg_jp_archery.tscn",
		"res://assets/scenes/buildings/bldg_jp_stable.tscn",
		"res://assets/scenes/buildings/bldg_jp_forge.tscn",
		"res://assets/scenes/buildings/bldg_jp_shrine.tscn",
		"res://assets/scenes/buildings/bldg_jp_house.tscn",
		"res://assets/scenes/buildings/bldg_jp_farm.tscn",
		"res://assets/scenes/buildings/bldg_jp_mill.tscn",
		"res://assets/scenes/buildings/bldg_jp_lumber.tscn",
		"res://assets/scenes/buildings/bldg_jp_mining.tscn",
		"res://assets/scenes/buildings/bldg_jp_market.tscn",
		"res://assets/scenes/buildings/bldg_jp_tower.tscn",
		"res://assets/scenes/buildings/bldg_jp_gate.tscn",
		"res://assets/scenes/buildings/bldg_jp_wall.tscn",
		"res://assets/scenes/buildings/bldg_scaffolding.tscn",
		"res://assets/scenes/buildings/era3_pagoda_tier.tscn",
		"res://assets/scenes/buildings/era4_tenshu_crown.tscn",
		"res://assets/scenes/buildings/era_forge_tatara.tscn",
	],
	"res://assets/scenes/nature_props": [
		"res://assets/scenes/nature_props/animal_amaterasu_wolf.tscn",
		"res://assets/scenes/nature_props/yokai_kitsune.tscn",
		"res://assets/scenes/nature_props/yokai_oni.tscn",
		"res://assets/scenes/nature_props/yokai_tengu.tscn",
		"res://assets/scenes/nature_props/yokai_kappa.tscn",
		"res://assets/scenes/nature_props/animal_deer.tscn",
		"res://assets/scenes/nature_props/animal_fox.tscn",
		"res://assets/scenes/nature_props/animal_sheep.tscn",
		"res://assets/scenes/nature_props/animal_wolf.tscn",
		"res://assets/scenes/nature_props/prop_torii_gate.tscn",
		"res://assets/scenes/nature_props/prop_drum_bridge.tscn",
		"res://assets/scenes/nature_props/prop_stone_lantern.tscn",
		"res://assets/scenes/nature_props/prop_jizo_shrine.tscn",
		"res://assets/scenes/nature_props/prop_chochin_stand.tscn",
		"res://assets/scenes/nature_props/tree_sakura.tscn",
		"res://assets/scenes/nature_props/tree_maple.tscn",
		"res://assets/scenes/nature_props/tree_pine.tscn",
		"res://assets/scenes/nature_props/tree_bamboo.tscn",
		"res://assets/scenes/nature_props/res_gold_mine.tscn",
		"res://assets/scenes/nature_props/res_stone_mine.tscn",
		"res://assets/scenes/nature_props/res_berry_bush.tscn",
	],
}

const LOOPING_ANIM_CLIPS := [
	"Idle", "Walk", "Run", "Fly", "Attack", "Attack2", "Chop", "Mine", "Farm",
	"Forage", "Butcher", "Build", "Carry", "DanceSpin", "Eat"
]
const ONESHOT_ANIM_CLIPS := [
	"Death", "Emerge", "Awaken", "CastSlam", "CastSummon", "CastDevour",
	"Transform", "Leap"
]

const GALLERY_CATEGORIES := [
	{ "id": "all", "label": "Все" },
	{ "id": "heroes", "label": "Герои и Дракон" },
	{ "id": "demons", "label": "Демоны" },
	{ "id": "clans", "label": "Кланы (5)" },
	{ "id": "warriors", "label": "Воины" },
	{ "id": "buildings", "label": "Здания" },
	{ "id": "yokai", "label": "Ёкаи и Природа" },
]

const CLAN_UNIT_NAMES := [
	"unit_oda_tanegashima",
	"unit_takeda_akazonae",
	"unit_tokugawa_hatamoto",
	"unit_iga_jonin",
	"unit_uesugi_yamabushi",
]

const DISPLAY_NAMES_RU := {
	"unit_hero_onijutsu": "Герой Ондзюцу (Владыка Пламени)",
	"unit_hero_dzumamoto": "Герой Дзумамото (Мудрец Солнца)",
	"unit_hero_shiro": "Герой Сиро и Дракон Кансай",
	"unit_hero_tanzen": "Герой Тандзен (Охотник на Демонов)",
	"unit_hero_yukihime": "Герой Юкихимэ (Княжна Мороза)",
	"unit_ram_bomb_cart": "Баранья повозка (Троянский подрыв)",
	"bldg_jp_siege_workshop": "Осадная Мастерская",
	"unit_daimyo": "Даймё Клана",
	"demon_akuryo": "Демон Акурё (Тень Одержимости)",
	"demon_jorogumo": "Демон Дзёрогумо (Паучья Дева)",
	"demon_ondeko": "Демон Ондэко (Вихрь Барабана)",
	"demon_suuiba": "Демон Сууиба (Кровавый Клинок)",
	"unit_oda_tanegashima": "Ода · Танэгасима (Залп)",
	"unit_takeda_akazonae": "Такэда · Акадзонаэ (Красная Конница)",
	"unit_tokugawa_hatamoto": "Токугава · Хатамото (Гвардия)",
	"unit_iga_jonin": "Ига · Дзёнин (Мастер Теней)",
	"unit_uesugi_yamabushi": "Уэсуги · Ямабуси (Духовный Воин)",
	"unit_villager": "Крестьянин (Эпохи I–IV)",
	"unit_ashigaru": "Асигару (Копейщик)",
	"unit_samurai": "Самурай (Катана)",
	"unit_yumi": "Юми (Лучник)",
	"unit_cavalry": "Конница Самураев",
	"unit_shinobi": "Синоби (Лазутчик)",
	"unit_sohei": "Сохэй (Боевой Монах)",
	"unit_teppo": "Тэппо (Аркебузир)",
	"unit_ozutsu": "Одзуцу (Осадная Пушка)",
	"unit_terracotta_warrior": "Терракотовый Воин",
	"animal_amaterasu_wolf": "Волк Аматэрасу",
	"yokai_kitsune": "Богиня Кицунэ (Девятихвостая)",
	"yokai_oni": "Демон Они (Горный Исполин)",
	"yokai_tengu": "Тэнгу (Владыка Ветра)",
	"yokai_kappa": "Каппа (Речной Дух)",
	"animal_deer": "Пятнистый Олень",
	"animal_fox": "Лисица",
	"animal_sheep": "Овца",
	"animal_wolf": "Дикий Волк",
	"bldg_jp_tc": "Главная Усадьба (Яката)",
	"bldg_jp_castle": "Замок Тэнсюкаку",
	"bldg_jp_hero_altar": "Алтарь Героев",
	"bldg_jp_demon_barracks": "Врата Демонов",
	"bldg_jp_forge": "Кузница Татара",
	"bldg_jp_dojo": "Додзё Воинов",
	"bldg_jp_shrine": "Святилище Ками",
	"bldg_jp_gate": "Замковые Ворота",
	"bldg_scaffolding": "Бамбуковые Леса",
	"era3_pagoda_tier": "Ярус Пагоды (Эпоха III)",
	"era4_tenshu_crown": "Золотой Венчик Тэнсю (Эпоха IV)",
	"era_forge_tatara": "Печь Татара (Эпоха III+)",
}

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
var _sakura_particles: GPUParticles3D
var _focus_ring: MeshInstance3D

# Camera RTS / Portrait Orbit state
var _cam_target: Vector3 = Vector3(0.0, 1.4, 10.0)
var _cam_yaw: float = 0.42
var _cam_pitch: float = 0.34
var _cam_dist: float = 11.5
var _desired_target: Vector3 = Vector3(0.0, 1.4, 10.0)
var _desired_yaw: float = 0.42
var _desired_pitch: float = 0.34
var _desired_dist: float = 11.5
var _focus_mode: bool = true
var _auto_orbit: bool = true
var _dragging_orbit: bool = false
var _dragging_pan: bool = false

# Simulation / animation / ripple state
var _time_phase: int = TimePhase.DAY
var _quality_preset: int = QualityPreset.ULTRA_4K
var _ink_enabled: bool = true
var _sim_time: float = 0.0
var _ripple_timer: float = 0.0
var _ripple_cursor: int = 0
var _ripples: Array[Vector4] = []

# Gallery models registry
var _models: Array[Dictionary] = []
var _filtered_indices: Array[int] = []
var _active_category: String = "all"
var _focused_filtered_pos: int = 0
var _focused_model_idx: int = -1
var _spawned_prefab_count: int = 0
var _anim_players: Array[AnimationPlayer] = []
var _all_anim_names: Array[String] = []
var _current_anim_idx: int = 0
var _active_focus_clip: String = "Idle"

# HUD elements
var _hud_layer: CanvasLayer
var _perf_panel: PanelContainer
var _perf_label: Label
var _info_label: Label
var _cat_buttons: Dictionary = {} # cat_id -> Button
var _model_title_label: Label
var _model_stats_label: Label
var _anim_bar_box: HBoxContainer
var _orbit_btn: Button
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
	_build_focus_ring()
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

	# Initial gallery focus (honors CLI --focus=<name|cat>, defaults to Hero Shiro & Kansai Dragon!)
	_apply_initial_gallery_focus()
	_update_camera_transform()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_sim_time += dt
	_handle_camera_keyboard(dt)
	_update_focus_camera_lerp(dt)
	_update_water_ripples(dt)
	_update_living_gallery_models(dt)

	_hud_accum += dt
	if _hud_accum >= 0.2:
		_hud_accum = 0.0
		_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_desired_dist = clampf(_desired_dist * 0.88, 4.0, 90.0)
			if not _focus_mode:
				_cam_dist = _desired_dist
				_update_camera_transform()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_desired_dist = clampf(_desired_dist * 1.14, 4.0, 90.0)
			if not _focus_mode:
				_cam_dist = _desired_dist
				_update_camera_transform()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_orbit = mb.pressed
			if mb.pressed:
				_auto_orbit = false
				_update_orbit_btn_label()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging_pan = mb.pressed
			if mb.pressed:
				_focus_mode = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			_desired_yaw -= mm.relative.x * 0.006
			_desired_pitch = clampf(_desired_pitch + mm.relative.y * 0.005, 0.14, 1.32)
			_cam_yaw = _desired_yaw
			_cam_pitch = _desired_pitch
			_update_camera_transform()
		elif _dragging_pan:
			var speed := _cam_dist * 0.0022
			var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
			var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
			_cam_target -= right * mm.relative.x * speed
			_cam_target += fwd * mm.relative.y * speed
			_clamp_camera_target()
			_desired_target = _cam_target
			_update_camera_transform()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_LEFT or k == KEY_BRACKETLEFT:
			_step_focus_model(-1)
		elif k == KEY_RIGHT or k == KEY_BRACKETRIGHT:
			_step_focus_model(1)
		elif k == KEY_O:
			_auto_orbit = not _auto_orbit
			_update_orbit_btn_label()
		elif Input.is_action_just_pressed("cycle_time") or k == KEY_T:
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
			_enter_free_overview()


func _handle_camera_keyboard(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y -= 1.0
	if Input.is_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		move.x += 1.0

	var changed := false
	if move.length_squared() > 0.001:
		_focus_mode = false
		move = move.normalized()
		var pan_speed := clampf(_cam_dist * 0.95, 8.0, 60.0) * delta
		var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
		var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
		_cam_target += (right * move.x + fwd * move.y) * pan_speed
		_clamp_camera_target()
		_desired_target = _cam_target
		changed = true

	if Input.is_key_pressed(KEY_Q):
		_desired_yaw += 1.35 * delta
		_cam_yaw = _desired_yaw
		_auto_orbit = false
		changed = true
	if Input.is_key_pressed(KEY_E):
		_desired_yaw -= 1.35 * delta
		_cam_yaw = _desired_yaw
		_auto_orbit = false
		changed = true

	if changed:
		_update_camera_transform()


func _update_focus_camera_lerp(delta: float) -> void:
	if _focus_mode and _auto_orbit and not _dragging_orbit:
		_desired_yaw += delta * 0.24
	var alpha := 1.0 - exp(-6.5 * delta)
	_cam_target = _cam_target.lerp(_desired_target, alpha)
	_cam_dist = lerpf(_cam_dist, _desired_dist, alpha)
	_cam_pitch = lerpf(_cam_pitch, _desired_pitch, alpha)
	_cam_yaw = lerp_angle(_cam_yaw, _desired_yaw, alpha)
	_update_camera_transform()


func _clamp_camera_target() -> void:
	var lim := TERRAIN_SIZE * 0.44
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
	_env.tonemap_exposure = 1.04
	_env.tonemap_white = 1.14

	_env.sdfgi_enabled = false
	_env.sdfgi_cascades = 4
	_env.sdfgi_min_cell_size = 0.45
	_env.sdfgi_bounce_feedback = 0.65
	_env.sdfgi_use_occlusion = true

	_env.ssao_enabled = true
	_env.ssao_radius = 1.05
	_env.ssao_intensity = 0.72
	_env.ssil_enabled = false
	_env.ssil_intensity = 0.50

	_env.glow_enabled = true
	_env.glow_intensity = 0.46
	_env.glow_bloom = 0.14
	_env.glow_hdr_threshold = 1.06

	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_density = 0.0020
	_env.volumetric_fog_albedo = Color(0.92, 0.94, 0.96)
	_env.volumetric_fog_anisotropy = 0.74
	_env.volumetric_fog_length = 170.0

	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.12
	_env.adjustment_contrast = 1.04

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
	_sun.directional_shadow_max_distance = 155.0
	_sun.shadow_bias = 0.038
	_sun.shadow_normal_bias = 1.25
	_sun.light_volumetric_fog_energy = 2.30
	add_child(_sun)

	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "SkyBounceFillLight"
	_fill_light.shadow_enabled = false
	_fill_light.light_energy = 0.56
	_fill_light.rotation_degrees = Vector3(-36.0, 42.0, 0.0)
	add_child(_fill_light)


func _build_camera_and_sobel() -> void:
	_camera = Camera3D.new()
	_camera.name = "ArenaCamera"
	_camera.fov = 44.0
	_camera.near = 0.2
	_camera.far = 680.0
	add_child(_camera)

	var sobel_shader := load(SHADER_SOBEL) as Shader
	if sobel_shader != null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		quad.flip_faces = true
		_sobel_mat = ShaderMaterial.new()
		_sobel_mat.shader = sobel_shader
		_sobel_mat.set_shader_parameter("enable_ink_pass", true)
		_sobel_mat.set_shader_parameter("outline_thickness", 1.94)
		_sobel_mat.set_shader_parameter("fade_start", 88.0)
		_sobel_mat.set_shader_parameter("fade_end", 175.0)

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

	var river_cut := 0.0
	if dist_river < 11.0:
		var t := clampf(dist_river / 11.0, 0.0, 1.0)
		var smooth_t := t * t * (3.0 - 2.0 * t)
		river_cut = lerpf(-2.2, 0.0, smooth_t)

	var ford_dist := absf(x)
	if ford_dist < 5.5 and dist_river < 9.5:
		var ford_w := 1.0 - clampf(ford_dist / 5.5, 0.0, 1.0)
		river_cut = lerpf(river_cut, -0.35, ford_w * 0.65)

	var plaza_dist := Vector2(maxf(0.0, absf(x) - 34.0), maxf(0.0, absf(z - 14.0) - 20.0)).length()
	var plaza_blend := clampf(plaza_dist / 16.0, 0.0, 1.0)

	var undulation := sin(x * 0.06) * cos(z * 0.055) * 1.4 + sin((x + z) * 0.09) * 0.55
	var rim_r := Vector2(x, z).length()
	var rim_cliff := pow(clampf((rim_r - 40.0) / 30.0, 0.0, 1.0), 1.85) * 9.2

	var land_h := lerpf(0.95, 1.15 + undulation + rim_cliff, plaza_blend)
	return land_h + river_cut


func _build_valley_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half := TERRAIN_SIZE * 0.5
	var step := TERRAIN_SIZE / float(TERRAIN_RES)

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

	var splat_res := 128
	var img := Image.create(splat_res, splat_res, false, Image.FORMAT_RGBA8)
	for py in range(splat_res):
		var z := -half + (float(py) + 0.5) / float(splat_res) * TERRAIN_SIZE
		for px in range(splat_res):
			var x := -half + (float(px) + 0.5) / float(splat_res) * TERRAIN_SIZE
			var h := _sample_valley_height(x, z)
			var river_d := absf(z - _sample_river_center_z(x))

			var road_ns := absf(x - sin(z * 0.04) * 2.2)
			var road_ew := absf(z - 10.0)
			var w_road := 0.0
			if h > WATER_LEVEL + 0.08:
				w_road = maxf(
					1.0 - smoothstep(2.2, 4.2, road_ns),
					(1.0 - smoothstep(2.5, 4.6, road_ew)) * (1.0 - smoothstep(30.0, 38.0, absf(x)))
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

	# Seamless 360° Miyazaki Mountain Horizon + Snow-capped Mt. Fuji + Kasumi mist (ZERO exposed edge!)
	_build_arena_mountain_horizon(half)


func _build_arena_mountain_horizon(inner_half: float) -> void:
	var hroot := Node3D.new()
	hroot.name = "ArenaMiyazakiHorizon"
	add_child(hroot)

	var segs := 96
	var ring_radii := [inner_half - 1.5, inner_half + 24.0, inner_half + 64.0, inner_half + 128.0, inner_half + 215.0, inner_half + 290.0]
	var ring_roundness := [0.0, 0.25, 0.60, 0.85, 1.0, 1.0]
	var ring_count := ring_radii.size()
	var rings_pts: Array = []
	var rings_cols: Array = []
	for r_idx in range(ring_count):
		var pts := PackedVector3Array()
		var cols := PackedColorArray()
		pts.resize(segs + 1)
		cols.resize(segs + 1)
		var rad_h: float = float(ring_radii[r_idx])
		var rk: float = float(ring_roundness[r_idx])
		for i in range(segs + 1):
			var theta := (float(i % segs) / float(segs)) * TAU
			var cx := cos(theta)
			var cz := sin(theta)
			var mc := maxf(absf(cx), absf(cz))
			var sq_p := Vector2(cx / mc, cz / mc) * rad_h
			var cir_p := Vector2(cx, cz) * (rad_h * 1.12)
			var wp := sq_p.lerp(cir_p, rk)
			var wy: float
			var vc: Color
			if r_idx == 0:
				wy = _sample_valley_height(clampf(wp.x, -inner_half + 0.5, inner_half - 0.5), clampf(wp.y, -inner_half + 0.5, inner_half - 0.5)) - 0.25
				vc = Color(0.26, 0.46, 0.24)
			elif r_idx == 1:
				var eh := _sample_valley_height(clampf(wp.x, -inner_half + 1.0, inner_half - 1.0), clampf(wp.y, -inner_half + 1.0, inner_half - 1.0))
				wy = maxf(2.0, eh) + 6.5 + 4.5 * sin(theta * 6.0 + 0.5) + 2.5 * cos(theta * 11.0)
				vc = Color(0.20, 0.40, 0.24)
			elif r_idx == 2:
				wy = maxf(14.0, 24.0 + 10.0 * sin(theta * 5.0 - 0.8) + 6.0 * cos(theta * 11.0 + 1.0))
				vc = Color(0.22, 0.39, 0.37)
			elif r_idx == 3:
				wy = maxf(26.0, 44.0 + 15.0 * sin(theta * 6.0 + 1.3) + 9.0 * cos(theta * 13.0))
				var s3 := smoothstep(48.0, 62.0, wy)
				vc = Color(0.28, 0.40, 0.56).lerp(Color(0.93, 0.95, 1.0), s3)
			elif r_idx == 4:
				wy = maxf(38.0, 60.0 + 20.0 * sin(theta * 4.0 - 0.4) + 12.0 * cos(theta * 9.0 + 2.0))
				var s4 := smoothstep(54.0, 68.0, wy)
				vc = Color(0.40, 0.50, 0.66).lerp(Color(0.96, 0.97, 1.0), s4)
			else:
				wy = -22.0
				vc = Color(0.48, 0.56, 0.70)
			pts[i] = Vector3(wp.x, wy, wp.y)
			cols[i] = vc
		rings_pts.append(pts)
		rings_cols.append(cols)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r_idx in range(ring_count - 1):
		var p0: PackedVector3Array = rings_pts[r_idx]
		var p1: PackedVector3Array = rings_pts[r_idx + 1]
		var c0: PackedColorArray = rings_cols[r_idx]
		var c1: PackedColorArray = rings_cols[r_idx + 1]
		for i in range(segs):
			st.set_color(c0[i]); st.add_vertex(p0[i])
			st.set_color(c1[i]); st.add_vertex(p1[i])
			st.set_color(c0[i + 1]); st.add_vertex(p0[i + 1])
			st.set_color(c1[i]); st.add_vertex(p1[i])
			st.set_color(c1[i + 1]); st.add_vertex(p1[i + 1])
			st.set_color(c0[i + 1]); st.add_vertex(p0[i + 1])
	st.generate_normals()

	var mmat := StandardMaterial3D.new()
	mmat.vertex_color_use_as_albedo = true
	mmat.roughness = 0.96
	mmat.metallic = 0.0
	mmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mmat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var alps := MeshInstance3D.new()
	alps.name = "ArenaJapaneseAlps"
	alps.mesh = st.commit()
	alps.material_override = mmat
	alps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hroot.add_child(alps)

	# Snow-Capped Mount Fuji silhouette framing the shrine horizon behind Torii & river!
	var fst := SurfaceTool.new()
	fst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frings := 12; var fsegs := 36
	var fpts: Array = []; var fcols: Array = []
	for ri in range(frings + 1):
		var t := float(ri) / float(frings)
		var r := lerpf(108.0, 9.5, pow(t, 0.86))
		var by := 98.0 * pow(t, 1.48)
		var rp := PackedVector3Array(); var rc := PackedColorArray()
		rp.resize(fsegs + 1); rc.resize(fsegs + 1)
		for si in range(fsegs + 1):
			var ang := (float(si % fsegs) / float(fsegs)) * TAU
			var fl := sin(ang * 9.0) * 1.6 * (1.0 - t * 0.6)
			var yy := by + fl * 0.4
			rp[si] = Vector3(cos(ang) * (r + fl * 1.8), yy, sin(ang) * (r + fl * 1.8))
			var sk := smoothstep(52.0 + sin(ang * 7.0) * 5.0, 62.0 + sin(ang * 7.0) * 5.0, yy)
			rc[si] = Color(0.26, 0.36, 0.56).lerp(Color(0.97, 0.98, 1.0), sk)
		fpts.append(rp); fcols.append(rc)
	for ri in range(frings):
		var rp0: PackedVector3Array = fpts[ri]; var rp1: PackedVector3Array = fpts[ri + 1]
		var rc0: PackedColorArray = fcols[ri]; var rc1: PackedColorArray = fcols[ri + 1]
		for si in range(fsegs):
			fst.set_color(rc0[si]); fst.add_vertex(rp0[si])
			fst.set_color(rc0[si + 1]); fst.add_vertex(rp0[si + 1])
			fst.set_color(rc1[si]); fst.add_vertex(rp1[si])
			fst.set_color(rc0[si + 1]); fst.add_vertex(rp0[si + 1])
			fst.set_color(rc1[si + 1]); fst.add_vertex(rp1[si + 1])
			fst.set_color(rc1[si]); fst.add_vertex(rp1[si])
	fst.generate_normals()
	var fuji := MeshInstance3D.new()
	fuji.name = "ArenaMountFuji"
	fuji.mesh = fst.commit()
	fuji.position = Vector3(-92.0, -2.0, -195.0)
	fuji.material_override = mmat
	fuji.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hroot.add_child(fuji)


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
	plane.size = Vector2(TERRAIN_SIZE + 80.0, 44.0)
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
# 3. Landmarks, Stone Lanterns, Sakura Petals & Golden Focus Ring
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
	stage.name = "ShrineCourtyardStage"
	add_child(stage)

	# 1. Authentic Japanese Shrine Stone Courtyard Plaza beneath the Heroes & Demons showcase!
	var plaza_y := _sample_valley_height(0.0, 12.0)
	var stone_slab_mat := _make_comic_mat(Color(0.86, 0.82, 0.75), 0.90, 0.0, Color.BLACK, 0.0, false)
	if ResourceLoader.exists("res://assets/textures_4k/terrain/road_albedo.png"):
		stone_slab_mat.set_shader_parameter("tex_albedo", ResourceLoader.load("res://assets/textures_4k/terrain/road_albedo.png"))
		stone_slab_mat.set_shader_parameter("use_albedo_tex", true)
	if ResourceLoader.exists("res://assets/textures_4k/terrain/road_normal.png"):
		stone_slab_mat.set_shader_parameter("tex_normal", ResourceLoader.load("res://assets/textures_4k/terrain/road_normal.png"))
		stone_slab_mat.set_shader_parameter("use_normal_tex", true)
		stone_slab_mat.set_shader_parameter("normal_strength", 0.85)
	stone_slab_mat.set_shader_parameter("uv_scale", Vector2(7.0, 3.5))
	var walkway_slab_mat := stone_slab_mat.duplicate() as ShaderMaterial
	walkway_slab_mat.set_shader_parameter("uv_scale", Vector2(2.0, 5.0))
	var curb_mat := _make_comic_mat(Color(0.46, 0.45, 0.43), 0.92, 0.0, Color.BLACK, 0.0, true)
	var moss_border_mat := _make_comic_mat(Color(0.30, 0.48, 0.24), 0.94, 0.0, Color.BLACK, 0.0, false)

	var courtyard := MeshInstance3D.new()
	courtyard.name = "ShrineStonePlaza"
	var cbox := BoxMesh.new(); cbox.size = Vector3(32.0, 0.28, 16.0)
	courtyard.mesh = cbox
	courtyard.material_override = stone_slab_mat
	courtyard.position = Vector3(0.0, plaza_y - 0.09, 12.6)
	courtyard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(courtyard)

	# Stepped stone walkway leading North from the courtyard through the Vermilion Torii toward the Drum Bridge!
	var walkway := MeshInstance3D.new()
	walkway.name = "ShrineStoneWalkway"
	var wbox := BoxMesh.new(); wbox.size = Vector3(5.6, 0.24, 15.0)
	walkway.mesh = wbox
	walkway.material_override = walkway_slab_mat
	walkway.position = Vector3(0.0, plaza_y - 0.08, -1.8)
	walkway.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(walkway)

	# Carved Japanese stone corner curb posts framing the wider shrine terrace perimeter
	for cx_s in [-15.8, 15.8]:
		for cz_s in [4.6, 20.6]:
			var post := MeshInstance3D.new()
			var pbox := BoxMesh.new(); pbox.size = Vector3(0.58, 0.88, 0.58)
			post.mesh = pbox
			post.material_override = curb_mat
			post.position = Vector3(cx_s, plaza_y + 0.40, cz_s)
			stage.add_child(post)
			var cap := MeshInstance3D.new()
			var cpyr := CylinderMesh.new(); cpyr.top_radius = 0.08; cpyr.bottom_radius = 0.52; cpyr.height = 0.28; cpyr.radial_segments = 4
			cap.mesh = cpyr; cap.material_override = curb_mat
			cap.position = Vector3(cx_s, plaza_y + 0.96, cz_s); cap.rotation_degrees.y = 45.0
			stage.add_child(cap)

	# Low mossy stone step border along the courtyard rim
	var step_front := MeshInstance3D.new()
	var sfbox := BoxMesh.new(); sfbox.size = Vector3(33.2, 0.16, 17.0)
	step_front.mesh = sfbox
	step_front.material_override = moss_border_mat
	step_front.position = Vector3(0.0, plaza_y - 0.16, 12.6)
	step_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(step_front)

	# 2. Vermilion Torii Gate (prefer real sculpted prop_torii_gate.tscn!)
	var torii_z := _sample_river_center_z(0.0) + 9.2
	var torii_y := _sample_valley_height(0.0, torii_z)
	var torii: Node3D
	if ResourceLoader.exists("res://assets/scenes/nature_props/prop_torii_gate.tscn"):
		var tp := ResourceLoader.load("res://assets/scenes/nature_props/prop_torii_gate.tscn") as PackedScene
		torii = (tp.instantiate() as Node3D) if tp != null else _create_torii_gate()
		torii.scale = Vector3.ONE * 1.18
	else:
		torii = _create_torii_gate()
	torii.position = Vector3(0.0, torii_y, torii_z)
	stage.add_child(torii)

	# 3. Arched Drum Bridge spanning the Hokusai River right behind the Torii Gate!
	if ResourceLoader.exists("res://assets/scenes/nature_props/prop_drum_bridge.tscn"):
		var bp := ResourceLoader.load("res://assets/scenes/nature_props/prop_drum_bridge.tscn") as PackedScene
		if bp != null:
			var bridge := bp.instantiate() as Node3D
			if bridge != null:
				bridge.name = "ShrineDrumBridge"
				bridge.position = Vector3(0.0, WATER_LEVEL + 0.25, _sample_river_center_z(0.0))
				bridge.rotation.y = deg_to_rad(90.0)
				stage.add_child(bridge)

	# 4. Warm Stone Lanterns flanking the shrine walkway & courtyard
	var lantern_packed: PackedScene = null
	if ResourceLoader.exists("res://assets/scenes/nature_props/prop_stone_lantern.tscn"):
		lantern_packed = ResourceLoader.load("res://assets/scenes/nature_props/prop_stone_lantern.tscn") as PackedScene
	var lantern_coords := [
		Vector2(-4.4, torii_z + 2.4),
		Vector2(4.4, torii_z + 2.4),
		Vector2(-10.5, 6.4),
		Vector2(10.5, 6.4),
		Vector2(-14.2, 13.8),
		Vector2(14.2, 13.8),
	]
	for idx in range(lantern_coords.size()):
		var p: Vector2 = lantern_coords[idx]
		var ly := _sample_valley_height(p.x, p.y)
		var lantern: Node3D
		if lantern_packed != null:
			lantern = lantern_packed.instantiate() as Node3D
			var omni := OmniLight3D.new()
			omni.position = Vector3(0.0, 2.0, 0.0)
			omni.light_color = Color(1.0, 0.68, 0.30)
			omni.omni_range = 13.0
			omni.omni_attenuation = 1.35
			omni.shadow_enabled = false
			lantern.add_child(omni)
			_lantern_lights.append(omni)
		else:
			lantern = _create_stone_lantern(idx)
		lantern.position = Vector3(p.x, ly, p.y)
		stage.add_child(lantern)

	# 5. Ceremonial Framing Grove of Weeping Sakura, Crimson Maple & Jade Bamboo surrounding the Shrine Plaza!
	var tree_placements := [
		["res://assets/scenes/nature_props/tree_sakura.tscn", Vector2(-11.5, 2.5), 1.22, 0.4],
		["res://assets/scenes/nature_props/tree_sakura.tscn", Vector2(11.8, 2.2), 1.28, 2.1],
		["res://assets/scenes/nature_props/tree_sakura.tscn", Vector2(-17.5, 10.2), 1.35, 1.2],
		["res://assets/scenes/nature_props/tree_sakura.tscn", Vector2(17.8, 10.6), 1.32, 3.8],
		["res://assets/scenes/nature_props/tree_sakura.tscn", Vector2(-9.5, -23.5), 1.30, 0.8],
		["res://assets/scenes/nature_props/tree_sakura.tscn", Vector2(10.5, -24.0), 1.25, 2.7],
		["res://assets/scenes/nature_props/tree_maple.tscn", Vector2(-18.5, -3.5), 1.18, 1.5],
		["res://assets/scenes/nature_props/tree_maple.tscn", Vector2(18.5, -4.0), 1.22, 4.1],
		["res://assets/scenes/nature_props/tree_maple.tscn", Vector2(-23.0, 16.5), 1.25, 0.9],
		["res://assets/scenes/nature_props/tree_maple.tscn", Vector2(23.5, 16.0), 1.20, 2.4],
		["res://assets/scenes/nature_props/tree_bamboo.tscn", Vector2(-15.5, -19.5), 1.15, 0.3],
		["res://assets/scenes/nature_props/tree_bamboo.tscn", Vector2(16.2, -20.5), 1.18, 1.9],
		["res://assets/scenes/nature_props/tree_pine.tscn", Vector2(-26.0, -18.0), 1.35, 0.6],
		["res://assets/scenes/nature_props/tree_pine.tscn", Vector2(26.5, -17.5), 1.40, 2.2],
	]
	var tree_cache: Dictionary = {}
	for tp_entry in tree_placements:
		var tpath: String = str(tp_entry[0])
		if not tree_cache.has(tpath):
			tree_cache[tpath] = ResourceLoader.load(tpath) if ResourceLoader.exists(tpath) else null
		var tpacked := tree_cache[tpath] as PackedScene
		if tpacked == null:
			continue
		var tnode := tpacked.instantiate() as Node3D
		if tnode == null:
			continue
		var tpos2: Vector2 = tp_entry[1]
		var ty := _sample_valley_height(tpos2.x, tpos2.y)
		tnode.position = Vector3(tpos2.x, ty, tpos2.y)
		tnode.rotation.y = float(tp_entry[3])
		tnode.scale = Vector3.ONE * float(tp_entry[2])
		# Strip bamboo mound ring on bamboo backdrop props too
		if tpath.ends_with("tree_bamboo.tscn"):
			var bstack: Array[Node] = [tnode]
			while not bstack.is_empty():
				var cur: Node = bstack.pop_back()
				if cur is MeshInstance3D and cur.name == "Bamboo_Culms":
					_clean_bamboo_mesh_instance(cur as MeshInstance3D)
				for ch in cur.get_children():
					bstack.append(ch)
		stage.add_child(tnode)


func _create_torii_gate() -> Node3D:
	var root := Node3D.new()
	root.name = "ToriiGate4K"
	var vermilion := _make_comic_mat(Color(0.86, 0.14, 0.10), 0.42, 0.08, Color.BLACK, 0.0, false, 0)
	var black_lacquer := _make_comic_mat(Color(0.08, 0.07, 0.11), 0.30, 0.18)
	var gold_trim := _make_comic_mat(Color(0.95, 0.76, 0.22), 0.25, 0.78)

	for sx in [-2.6, 2.6]:
		var pillar := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.26; cyl.bottom_radius = 0.32; cyl.height = 6.2
		pillar.mesh = cyl; pillar.material_override = vermilion; pillar.position = Vector3(sx, 3.1, 0.0)
		root.add_child(pillar)

		var base := MeshInstance3D.new()
		var bcyl := CylinderMesh.new()
		bcyl.top_radius = 0.40; bcyl.bottom_radius = 0.46; bcyl.height = 0.75
		base.mesh = bcyl; base.material_override = black_lacquer; base.position = Vector3(sx, 0.37, 0.0)
		root.add_child(base)

	var kasagi := MeshInstance3D.new()
	var kbox := BoxMesh.new(); kbox.size = Vector3(8.2, 0.46, 0.68)
	kasagi.mesh = kbox; kasagi.material_override = black_lacquer; kasagi.position = Vector3(0.0, 6.25, 0.0)
	root.add_child(kasagi)

	var shimaki := MeshInstance3D.new()
	var sbox := BoxMesh.new(); sbox.size = Vector3(7.6, 0.34, 0.56)
	shimaki.mesh = sbox; shimaki.material_override = vermilion; shimaki.position = Vector3(0.0, 5.90, 0.0)
	root.add_child(shimaki)

	var nuki := MeshInstance3D.new()
	var nbox := BoxMesh.new(); nbox.size = Vector3(6.8, 0.32, 0.32)
	nuki.mesh = nbox; nuki.material_override = vermilion; nuki.position = Vector3(0.0, 4.95, 0.0)
	root.add_child(nuki)

	var tablet := MeshInstance3D.new()
	var tbox := BoxMesh.new(); tbox.size = Vector3(0.75, 0.98, 0.16)
	tablet.mesh = tbox; tablet.material_override = gold_trim; tablet.position = Vector3(0.0, 5.45, 0.0)
	root.add_child(tablet)

	return root


func _create_stone_lantern(idx: int) -> Node3D:
	var root := Node3D.new()
	root.name = "StoneLantern_%d" % idx
	var stone := _make_comic_mat(Color(0.46, 0.48, 0.54), 0.88, 0.04)
	var paper_glow := _make_comic_mat(Color(1.0, 0.88, 0.62), 0.65, 0.0, Color(1.0, 0.64, 0.24), 1.8)
	_lantern_mats.append(paper_glow)

	var post := MeshInstance3D.new()
	var pcyl := CylinderMesh.new(); pcyl.top_radius = 0.20; pcyl.bottom_radius = 0.32; pcyl.height = 1.65
	post.mesh = pcyl; post.material_override = stone; post.position = Vector3(0.0, 0.82, 0.0)
	root.add_child(post)

	var fire_box := MeshInstance3D.new()
	var fbox := BoxMesh.new(); fbox.size = Vector3(0.48, 0.56, 0.48)
	fire_box.mesh = fbox; fire_box.material_override = paper_glow; fire_box.position = Vector3(0.0, 1.92, 0.0)
	root.add_child(fire_box)

	var roof := MeshInstance3D.new()
	var rpyr := CylinderMesh.new(); rpyr.top_radius = 0.08; rpyr.bottom_radius = 0.68; rpyr.height = 0.46; rpyr.radial_segments = 4
	roof.mesh = rpyr; roof.material_override = stone; roof.position = Vector3(0.0, 2.40, 0.0); roof.rotation_degrees.y = 45.0
	root.add_child(roof)

	var omni := OmniLight3D.new()
	omni.name = "LanternGlow_%d" % idx
	omni.position = Vector3(0.0, 1.95, 0.0)
	omni.light_color = Color(1.0, 0.65, 0.28)
	omni.omni_range = 14.0
	omni.omni_attenuation = 1.35
	omni.shadow_enabled = false
	root.add_child(omni)
	_lantern_lights.append(omni)

	return root


func _build_sakura_petals() -> void:
	_sakura_particles = GPUParticles3D.new()
	_sakura_particles.name = "SakuraPetalsMiyazaki"
	_sakura_particles.amount = 360
	_sakura_particles.lifetime = 9.0
	_sakura_particles.preprocess = 2.5
	_sakura_particles.visibility_aabb = AABB(Vector3(-48, -4, -48), Vector3(96, 36, 96))
	_sakura_particles.position = Vector3(0.0, 14.0, 8.0)

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(40.0, 4.5, 40.0)
	pmat.direction = Vector3(0.85, -0.36, 0.32)
	pmat.spread = 28.0
	pmat.initial_velocity_min = 1.4
	pmat.initial_velocity_max = 3.0
	pmat.gravity = Vector3(0.45, -0.82, 0.22)
	pmat.angular_velocity_min = -140.0
	pmat.angular_velocity_max = 140.0
	pmat.scale_min = 0.78
	pmat.scale_max = 1.18
	pmat.color = Color(1.0, 0.78, 0.88, 0.88)
	_sakura_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.18)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var smat := ShaderMaterial.new()
		smat.shader = petal_sh
		quad.material = smat
	else:
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		dmat.albedo_color = Color(1.0, 0.78, 0.87, 0.85)
		quad.material = dmat
	_sakura_particles.draw_pass_1 = quad
	add_child(_sakura_particles)


func _build_focus_ring() -> void:
	# Refined thin calligraphic antique-gold Sumi-e Enso (円相) pedestal ring!
	var res := 128
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var half := float(res) * 0.5
	for py in range(res):
		var dy := (float(py) + 0.5 - half) / half
		for px in range(res):
			var dx := (float(px) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r > 0.99 or r < 0.60:
				continue
			var ang := fposmod(atan2(dy, dx) + TAU, TAU)
			var t := ang / TAU
			var rc := 0.84 + 0.012 * sin(ang * 2.0 + 0.5)
			var w := 0.026 * (1.15 - 0.45 * t)
			var dr := absf(r - rc)
			var core := 1.0 - smoothstep(w * 0.45, w * 1.15, dr)
			var glow := exp(-pow(dr / (w * 1.8), 2.0)) * 0.14
			var bristle := 0.85 + 0.15 * sin(r * 95.0 + ang * 4.0)
			var gap := smoothstep(0.015, 0.075, t) * (1.0 - smoothstep(0.89, 0.965, t))
			var a := clampf((core * bristle + glow) * gap, 0.0, 1.0)
			if a > 0.005:
				img.set_pixel(px, py, Color(0.86, 0.64, 0.16, a))
	img.generate_mipmaps()
	var enso_tex := ImageTexture.create_from_image(img)

	var pmesh := PlaneMesh.new()
	pmesh.size = Vector2(2.20, 2.20)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_texture = enso_tex
	rmat.albedo_color = Color(0.92, 0.72, 0.22, 0.88)
	rmat.render_priority = 2
	_focus_ring = MeshInstance3D.new()
	_focus_ring.name = "GalleryFocusRing"
	_focus_ring.mesh = pmesh
	_focus_ring.material_override = rmat
	_focus_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_focus_ring.visible = false
	add_child(_focus_ring)


# =============================================================================
# 4. Auto-Spawner & Interactive Metadata Registry for ALL 66 Prefabs
# =============================================================================

func _classify_model_category(dir_path: String, mname: String) -> String:
	if dir_path.ends_with("/heroes") or mname == "unit_daimyo":
		return "heroes"
	if dir_path.ends_with("/demons"):
		return "demons"
	if CLAN_UNIT_NAMES.has(mname):
		return "clans"
	if dir_path.ends_with("/units"):
		return "warriors"
	if dir_path.ends_with("/buildings"):
		return "buildings"
	return "yokai"


func _category_label_ru(cat_id: String) -> String:
	for c in GALLERY_CATEGORIES:
		if str(c["id"]) == cat_id:
			return str(c["label"])
	return cat_id


func _pretty_model_title(mname: String) -> String:
	if DISPLAY_NAMES_RU.has(mname):
		return str(DISPLAY_NAMES_RU[mname])
	return mname.replace("_", " ").capitalize()


func _spawn_all_prefabs() -> void:
	_showcase_root = Node3D.new()
	_showcase_root.name = "AutoSpawnedPrefabs"
	add_child(_showcase_root)

	var clan_palette := [
		Color.html("#c82626"), # Oda Crimson
		Color.html("#d9531e"), # Takeda Vermilion
		Color.html("#2458a8"), # Tokugawa Cobalt
		Color.html("#4c2a85"), # Iga Violet
		Color.html("#1e8268"), # Uesugi Jade
	]

	var rows := [
		{ "dir": "res://assets/scenes/heroes", "z": 10.0, "spacing": 6.4 },
		{ "dir": "res://assets/scenes/demons", "z": 16.5, "spacing": 5.8 },
		{ "dir": "res://assets/scenes/units", "z": 23.0, "spacing": 3.8 },
		{ "dir": "res://assets/scenes/buildings", "z": 34.0, "spacing": 9.8 },
		{ "dir": "res://assets/scenes/nature_props", "z": -1.5, "spacing": 5.2 },
	]

	var model_counter := 0
	for row in rows:
		var dir_path: String = str(row["dir"])
		var files: Array[String] = []
		_collect_tscn(dir_path, files)
		# Merge canonical 66-asset manifest via ResourceLoader.exists so exported PCK / SettingsModal launches NEVER miss a single model!
		var canonical: Array = CANONICAL_ROW_MANIFEST.get(dir_path, [])
		for cpath_var in canonical:
			var cpath := str(cpath_var)
			if not files.has(cpath) and ResourceLoader.exists(cpath):
				files.append(cpath)
		files.sort()
		if files.is_empty():
			continue

		var count := files.size()
		var spacing: float = float(row["spacing"])
		var row_z: float = float(row["z"])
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
			var mname := path.get_file().get_basename()
			var cat_id := _classify_model_category(dir_path, mname)
			var px := start_x + float(i) * spacing
			var py := _sample_valley_height(px, row_z)
			# Seat Heroes & Demons cleanly atop the raised Japanese Shrine Stone Plaza!
			if row_z >= 8.0 and row_z <= 19.0 and absf(px) <= 14.5:
				py = maxf(py, _sample_valley_height(0.0, 12.0) + 0.05)
			n3d.position = Vector3(px, py, row_z)
			_showcase_root.add_child(n3d)
			_spawned_prefab_count += 1
			model_counter += 1

			# Inspect rig, apply vibrant clan colors, disable AnimationTree, configure loops & attach SpringBones!
			var team_col: Color = clan_palette[i % clan_palette.size()]
			if mname == "unit_oda_tanegashima": team_col = clan_palette[0]
			elif mname == "unit_takeda_akazonae": team_col = clan_palette[1]
			elif mname == "unit_tokugawa_hatamoto": team_col = clan_palette[2]
			elif mname == "unit_iga_jonin": team_col = clan_palette[3]
			elif mname == "unit_uesugi_yamabushi": team_col = clan_palette[4]

			var info := _prepare_gallery_model(n3d, mname, cat_id, team_col, model_counter)
			info["pos"] = n3d.position
			info["base_y"] = py
			_models.append(info)

			# Crisp floating nameplate above model
			var lbl := Label3D.new()
			lbl.text = _pretty_model_title(mname)
			lbl.position = Vector3(0.0, float(info["label_y"]), 0.0)
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.font_size = 32
			lbl.outline_size = 10
			lbl.modulate = Color(1.0, 0.94, 0.78)
			n3d.add_child(lbl)


func _prepare_gallery_model(root: Node3D, mname: String, cat_id: String, team_col: Color, idx_seed: int) -> Dictionary:
	var mesh_count := 0
	var ap: AnimationPlayer = null
	var skel: Skeleton3D = null
	var spring_sims: Array = []
	var joro_maiden: Array[Node3D] = []
	var joro_spider: Array[Node3D] = []

	var max_y := 2.4
	var max_r := 1.1

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var cname := cur.name
		if cur is AnimationTree:
			(cur as AnimationTree).active = false
		elif cur is AnimationPlayer and ap == null:
			ap = cur as AnimationPlayer
		elif cur is Skeleton3D and skel == null:
			skel = cur as Skeleton3D
		elif cur is SpringBoneSimulator3D:
			var sb := cur as SpringBoneSimulator3D
			sb.active = true
			spring_sims.append(sb)
		elif cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mesh_count += 1
			# Strip bamboo base mound ring on tree_bamboo too!
			if mname == "tree_bamboo" and mi.name == "Bamboo_Culms" and mi.mesh != null:
				_clean_bamboo_mesh_instance(mi)
			if mi.mesh != null:
				var ab := mi.mesh.get_aabb()
				max_y = maxf(max_y, ab.position.y + ab.size.y)
				max_r = maxf(max_r, maxf(ab.size.x, ab.size.z) * 0.5)
				for s in range(mi.mesh.get_surface_count()):
					var mat := mi.get_active_material(s)
					if mat is ShaderMaterial:
						var smat := mat as ShaderMaterial
						var upc: Variant = smat.get_shader_parameter("use_player_color")
						# Preserve bold Vagabond / Okami Sumi-e ink hulls on ALL showcase models!
						if upc is bool and upc:
							var dup := smat.duplicate() as ShaderMaterial
							dup.set_shader_parameter("u_player_color", team_col)
							mi.set_surface_override_material(s, dup)
		# Clean up Villager overlapping tools / Era gear on gallery display
		if mname == "unit_villager" and cur is Node3D:
			var hide_prefixes := ["Tool_Axe", "Tool_Pick", "Tool_Hammer", "Tool_Hoe", "Tool_Knife", "Carry_Wood", "Carry_Ore", "Carry_Grain", "Era2_Gear", "Era3_Gear", "Era4_Gear"]
			for hp in hide_prefixes:
				if cname.begins_with(hp) or cname.to_lower().begins_with("ricehat"):
					(cur as Node3D).visible = false
					break
		elif mname == "demon_jorogumo" and cur is Node3D:
			if cname.begins_with("Jorogumo_MaidenSkirt"):
				joro_maiden.append(cur as Node3D)
			elif cname.begins_with("Jorogumo_SpiderParts"):
				joro_spider.append(cur as Node3D)
				(cur as Node3D).visible = false
		for ch in cur.get_children():
			stack.append(ch)

	# Attach runtime SpringBoneSimulator3D secondary wind physics on capes/cloaks/whiskers/hagoromo/ribbons/tails!
	if skel != null and spring_sims.is_empty():
		_attach_gallery_spring_bones(skel, spring_sims)

	# Cache bone hooks for continuous Hero/Demon showcase motion
	var bone_hooks: Dictionary = {}
	if skel != null:
		for bname in ["SolarHalo", "OrbRing", "SoulOrbit", "MonRing"]:
			var bidx := skel.find_bone(bname)
			if bidx >= 0:
				bone_hooks[bname] = {
					"idx": bidx,
					"rest_rot": skel.get_bone_rest(bidx).basis.get_rotation_quaternion(),
				}

	# Configure looping & one-shot clips and start Idle with per-model desync!
	var clips: Array[String] = []
	if ap != null:
		_anim_players.append(ap)
		for an in ap.get_animation_list():
			var an_str := String(an)
			if an_str == "RESET":
				continue
			var anim_res := ap.get_animation(an)
			if anim_res != null:
				var short_n := an_str.get_slice("/", an_str.get_slice_count("/") - 1)
				if LOOPING_ANIM_CLIPS.has(short_n):
					anim_res.loop_mode = Animation.LOOP_LINEAR
				elif ONESHOT_ANIM_CLIPS.has(short_n):
					anim_res.loop_mode = Animation.LOOP_NONE
			clips.append(an_str)
			if not _all_anim_names.has(an_str):
				_all_anim_names.append(an_str)
		clips.sort()
		var start_clip := "Idle" if ap.has_animation("Idle") else (clips[0] if not clips.is_empty() else "")
		if not start_clip.is_empty():
			ap.play(start_clip)
			var ares := ap.get_animation(start_clip)
			if ares != null and ares.length > 0.12:
				ap.seek(fmod(float(idx_seed) * 0.37, ares.length), true)

	# Signature subtle hero/demon glow lights (shadowless -> zero extra shadow passes)
	if mname == "unit_hero_onijutsu":
		var ol := OmniLight3D.new()
		ol.position = Vector3(0.0, 1.6, 0.3); ol.light_color = Color(1.0, 0.44, 0.14)
		ol.light_energy = 2.4; ol.omni_range = 8.0; ol.shadow_enabled = false
		root.add_child(ol)
	elif mname == "unit_hero_dzumamoto":
		var dl := OmniLight3D.new()
		dl.position = Vector3(0.0, 2.0, 0.2); dl.light_color = Color(1.0, 0.88, 0.38)
		dl.light_energy = 2.4; dl.omni_range = 8.5; dl.shadow_enabled = false
		root.add_child(dl)

	var clamped_h := clampf(max_y, 1.8, 10.5)
	var focus_h := clampf(clamped_h * 0.48, 1.0, 4.6)
	var focus_dist := clampf(maxf(clamped_h * 2.15, max_r * 2.45), 7.8, 16.5)
	if cat_id == "heroes" or cat_id == "demons":
		focus_dist = clampf(focus_dist, 8.0, 12.2)

	var spring_count := 0
	for sb_var in spring_sims:
		spring_count += (sb_var as SpringBoneSimulator3D).setting_count

	return {
		"name": mname,
		"title": _pretty_model_title(mname),
		"category": cat_id,
		"node": root,
		"mesh_count": mesh_count,
		"spring_count": spring_count,
		"spring_sims": spring_sims,
		"anim_player": ap,
		"anim_clips": clips,
		"skeleton": skel,
		"bone_hooks": bone_hooks,
		"joro_maiden": joro_maiden,
		"joro_spider": joro_spider,
		"radius": clampf(max_r, 0.8, 5.5),
		"focus_height": focus_h,
		"focus_dist": focus_dist,
		"label_y": clamped_h + 0.85,
		"active_clip": "Idle" if clips.has("Idle") else (clips[0] if not clips.is_empty() else ""),
	}


func _clean_bamboo_mesh_instance(mi: MeshInstance3D) -> void:
	var src := mi.mesh
	if src == null or src.get_surface_count() == 0:
		return
	var arrs := src.surface_get_arrays(0)
	if arrs.is_empty():
		return
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var indices: Variant = arrs[Mesh.ARRAY_INDEX]
	if indices is PackedInt32Array and (indices as PackedInt32Array).size() >= 3:
		var idx_arr: PackedInt32Array = indices as PackedInt32Array
		var kept := PackedInt32Array()
		for ti in range(0, idx_arr.size() - 2, 3):
			var a := idx_arr[ti]; var b := idx_arr[ti + 1]; var c := idx_arr[ti + 2]
			if maxf(verts[a].y, maxf(verts[b].y, verts[c].y)) <= 0.24:
				continue
			kept.append(a); kept.append(b); kept.append(c)
		if kept.size() >= 3:
			arrs[Mesh.ARRAY_INDEX] = kept
	var shifted := verts.duplicate()
	for vi in range(shifted.size()):
		shifted[vi] = Vector3(shifted[vi].x, shifted[vi].y - 0.09, shifted[vi].z)
	arrs[Mesh.ARRAY_VERTEX] = shifted
	var new_mesh := ArrayMesh.new()
	new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	var mat := mi.get_active_material(0)
	if mat != null:
		new_mesh.surface_set_material(0, mat)
	mi.mesh = new_mesh


func _attach_gallery_spring_bones(skeleton: Skeleton3D, spring_sims: Array) -> void:
	var specs := [
		["cape1", "cape3", 1.25, 0.28, 0.42, 0.05],
		["Cloak1", "Cloak2", 1.20, 0.26, 0.40, 0.05],
		["Hagoromo_L", "Hagoromo_L", 0.95, 0.22, 0.16, 0.03],
		["Hagoromo_R", "Hagoromo_R", 0.95, 0.22, 0.16, 0.03],
		["WhiskerL", "WhiskerL", 0.90, 0.18, 0.12, 0.03],
		["WhiskerR", "WhiskerR", 0.90, 0.18, 0.12, 0.03],
		["Tail1", "Tail4", 1.45, 0.28, 0.18, 0.06],
		["Tail_1", "Tail_3", 1.30, 0.26, 0.20, 0.05],
		["RibbonL", "RibbonL", 1.00, 0.22, 0.26, 0.03],
		["RibbonR", "RibbonR", 1.00, 0.22, 0.26, 0.03],
		["HairBack", "HairBack", 1.15, 0.24, 0.34, 0.03],
		["HairL", "HairL", 1.15, 0.24, 0.34, 0.03],
		["HairR", "HairR", 1.15, 0.24, 0.34, 0.03],
		["SkirtBack", "SkirtBack", 1.20, 0.26, 0.40, 0.04],
		["SkirtFront", "SkirtFront", 1.20, 0.26, 0.40, 0.04],
	]
	var valid_chains: Array = []
	for sp in specs:
		var rname: String = str(sp[0])
		var ename: String = str(sp[1])
		if skeleton.find_bone(rname) < 0:
			continue
		if skeleton.find_bone(ename) < 0:
			ename = rname
		valid_chains.append([rname, ename, float(sp[2]), float(sp[3]), float(sp[4]), float(sp[5])])
	if valid_chains.is_empty():
		return
	var sim := SpringBoneSimulator3D.new()
	sim.name = "SecondaryWindPhysics"
	skeleton.add_child(sim)
	sim.setting_count = valid_chains.size()
	for ci in range(valid_chains.size()):
		var ch: Array = valid_chains[ci]
		var rname: String = str(ch[0])
		var ename: String = str(ch[1])
		sim.set_root_bone_name(ci, rname)
		sim.set_end_bone_name(ci, ename)
		sim.set_stiffness(ci, float(ch[2]))
		sim.set_drag(ci, float(ch[3]))
		sim.set_gravity(ci, float(ch[4]))
		sim.set_gravity_direction(ci, Vector3(0.0, -1.0, 0.0))
		sim.set_radius(ci, float(ch[5]))
		if rname == ename:
			sim.set_extend_end_bone(ci, true)
			sim.set_end_bone_length(ci, 0.24)
	sim.active = true
	spring_sims.append(sim)


func _update_living_gallery_models(delta: float) -> void:
	var wind_dir := Vector3(
		sin(_sim_time * 1.7) * 0.28,
		-1.0,
		cos(_sim_time * 1.3) * 0.22
	).normalized()
	var cam_pos := _camera.global_position if _camera != null else Vector3.ZERO

	for m in _models:
		var n3d: Node3D = m["node"]
		if not is_instance_valid(n3d):
			continue
		var mname: String = str(m["name"])
		var skel: Skeleton3D = m["skeleton"]
		var bhooks: Dictionary = m["bone_hooks"]
		var base_y: float = float(m["base_y"])

		# Subtle living Hero/Demon showcase motion
		if mname == "unit_hero_dzumamoto":
			n3d.position.y = base_y + 0.30 + 0.12 * sin(_sim_time * 2.4)
			if skel != null and bhooks.has("SolarHalo"):
				var hi: Dictionary = bhooks["SolarHalo"]
				skel.set_bone_pose_rotation(int(hi["idx"]), (hi["rest_rot"] as Quaternion) * Quaternion(Vector3.FORWARD, _sim_time * 1.5))
			if skel != null and bhooks.has("OrbRing"):
				var oi: Dictionary = bhooks["OrbRing"]
				skel.set_bone_pose_rotation(int(oi["idx"]), (oi["rest_rot"] as Quaternion) * Quaternion(Vector3.UP, _sim_time * 2.2))
		elif mname == "demon_akuryo":
			n3d.position.y = base_y + 0.26 + 0.14 * sin(_sim_time * 3.2)
			if skel != null and bhooks.has("SoulOrbit"):
				var si: Dictionary = bhooks["SoulOrbit"]
				skel.set_bone_pose_rotation(int(si["idx"]), (si["rest_rot"] as Quaternion) * Quaternion(Vector3.UP, _sim_time * 2.6))
		elif mname == "demon_ondeko":
			if skel != null and bhooks.has("MonRing"):
				var mi: Dictionary = bhooks["MonRing"]
				var spd := 7.0 if str(m["active_clip"]) == "DanceSpin" else 1.6
				skel.set_bone_pose_rotation(int(mi["idx"]), (mi["rest_rot"] as Quaternion) * Quaternion(Vector3.FORWARD, _sim_time * spd))
			if str(m["active_clip"]) == "DanceSpin":
				n3d.rotate_y(delta * 5.2)

		# Keep SpringBones active within 44m of camera & blow valley wind gusts!
		var d := cam_pos.distance_to(n3d.position)
		var sp_on := d < 44.0
		for sb_var in m["spring_sims"]:
			if is_instance_valid(sb_var):
				var sb := sb_var as SpringBoneSimulator3D
				sb.active = sp_on
				if sp_on:
					for si in range(sb.setting_count):
						sb.set_gravity_direction(si, wind_dir)

	if _focus_ring != null and _focus_ring.visible:
		_focus_ring.rotate_y(delta * 0.65)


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
			else:
				var low := item.to_lower()
				if low.ends_with(".tscn.remap"):
					var clean_path := full.substr(0, full.length() - 6)
					if not out.has(clean_path):
						out.append(clean_path)
				elif low.ends_with(".tscn"):
					if not out.has(full):
						out.append(full)
		item = dir.get_next()
	dir.list_dir_end()


# =============================================================================
# 5. Interactive Category Filtering, Portrait Focus Orbit & Animation Triggers
# =============================================================================

func _apply_initial_gallery_focus() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	var req_focus := str(gs.qa_focus_target).strip_edges().to_lower() if gs != null else ""
	_select_category("all", false)

	if _models.is_empty():
		_enter_free_overview()
		return

	# Match requested focus keyword (or default hero portrait: Shiro & Kansai Dragon!)
	var target_key := req_focus if not req_focus.is_empty() else "unit_hero_shiro"
	if target_key in ["heroes", "demons", "clans", "warriors", "buildings", "yokai"]:
		_select_category(target_key, true)
		_snap_camera_to_desired()
		return

	for fi in range(_filtered_indices.size()):
		var mi := _filtered_indices[fi]
		var mname := str(_models[mi]["name"]).to_lower()
		if target_key in mname:
			_focus_filtered_index(fi, true)
			_snap_camera_to_desired()
			return

	# Fallback: focus first hero if available, else index 0
	for fi in range(_filtered_indices.size()):
		if str(_models[_filtered_indices[fi]]["category"]) == "heroes":
			_focus_filtered_index(fi, true)
			_snap_camera_to_desired()
			return
	_focus_filtered_index(0, true)
	_snap_camera_to_desired()


func _snap_camera_to_desired() -> void:
	_cam_target = _desired_target
	_cam_dist = _desired_dist
	_cam_yaw = _desired_yaw
	_cam_pitch = _desired_pitch
	_update_camera_transform()


func _select_category(cat_id: String, auto_focus_first: bool = true) -> void:
	_active_category = cat_id
	_filtered_indices.clear()
	for i in range(_models.size()):
		if cat_id == "all" or str(_models[i]["category"]) == cat_id:
			_filtered_indices.append(i)

	# Highlight active category pill in gold
	for cid in _cat_buttons.keys():
		var btn: Button = _cat_buttons[cid]
		_style_gallery_button(btn, cid == cat_id)

	if auto_focus_first and not _filtered_indices.is_empty():
		_focus_filtered_index(0, false)


func _step_focus_model(delta_idx: int) -> void:
	if _filtered_indices.is_empty():
		return
	var next_pos := (_focused_filtered_pos + delta_idx) % _filtered_indices.size()
	if next_pos < 0:
		next_pos += _filtered_indices.size()
	_focus_filtered_index(next_pos, false)


func _focus_filtered_index(fpos: int, snap_yaw: bool = false) -> void:
	if fpos < 0 or fpos >= _filtered_indices.size():
		return
	_focused_filtered_pos = fpos
	_focused_model_idx = _filtered_indices[fpos]
	var m: Dictionary = _models[_focused_model_idx]
	var mpos: Vector3 = m["pos"]
	var fh: float = float(m["focus_height"])
	var fd: float = float(m["focus_dist"])
	var mrad: float = float(m["radius"])

	_focus_mode = true
	_desired_target = Vector3(mpos.x, mpos.y + fh, mpos.z)
	_desired_dist = fd
	_desired_pitch = 0.28 if str(m["category"]) != "buildings" else 0.36
	if snap_yaw:
		_desired_yaw = 0.48

	if _focus_ring != null:
		_focus_ring.visible = true
		_focus_ring.position = Vector3(mpos.x, mpos.y + 0.08, mpos.z)
		var ring_sc := clampf(mrad * 0.96, 1.0, 3.6)
		_focus_ring.scale = Vector3(ring_sc, 1.0, ring_sc)

	_active_focus_clip = str(m["active_clip"])
	_rebuild_focused_model_ui()
	_refresh_hud()


func _enter_free_overview() -> void:
	_focus_mode = false
	_auto_orbit = false
	_desired_target = Vector3(0.0, 1.6, 14.0)
	_desired_yaw = 0.38
	_desired_pitch = 0.54
	_desired_dist = 32.0
	if _focus_ring != null:
		_focus_ring.visible = false
	_update_orbit_btn_label()


func _play_focused_animation(clip: String) -> void:
	if _focused_model_idx < 0 or _focused_model_idx >= _models.size():
		return
	var m: Dictionary = _models[_focused_model_idx]
	var ap: AnimationPlayer = m["anim_player"]
	if ap == null or not ap.has_animation(clip):
		return
	ap.stop()
	ap.play(clip, 0.14)
	m["active_clip"] = clip
	_active_focus_clip = clip

	# Interactive Jorogumo morph toggle on Transform / Eat!
	if str(m["name"]) == "demon_jorogumo":
		var spider_on := (clip == "Transform" or clip == "Eat" or clip == "Attack")
		for sn in m["joro_maiden"]:
			(sn as Node3D).visible = not spider_on
		for sp in m["joro_spider"]:
			(sp as Node3D).visible = spider_on

	_rebuild_focused_model_ui()
	_refresh_hud()


func _cycle_animations() -> void:
	if _focused_model_idx >= 0 and _focused_model_idx < _models.size():
		var m: Dictionary = _models[_focused_model_idx]
		var clips: Array = m["anim_clips"]
		if not clips.is_empty():
			var cur_i := clips.find(str(m["active_clip"]))
			var next_clip: String = str(clips[(cur_i + 1) % clips.size()])
			_play_focused_animation(next_clip)
			return
	if _all_anim_names.is_empty():
		return
	_current_anim_idx = (_current_anim_idx + 1) % _all_anim_names.size()
	var clip: String = _all_anim_names[_current_anim_idx]
	for ap in _anim_players:
		if is_instance_valid(ap) and ap.has_animation(clip):
			ap.play(clip)
	_refresh_hud()


# =============================================================================
# 6. Time-of-Day Presets (Dawn / Day / Sunset / Night) & Graphics Presets
# =============================================================================

func _apply_time_of_day(phase: int) -> void:
	var lantern_energy := 0.0
	var lantern_em := 0.8

	match phase:
		TimePhase.DAY:
			# Radiant Miyazaki oblique 3/4 cross-lighting across the shrine valley (NEVER behind camera!)
			_sun.rotation_degrees = Vector3(-31.0, 138.0, 0.0)
			_sun.light_color = Color(1.0, 0.94, 0.80)
			_sun.light_energy = 2.40
			_fill_light.light_color = Color(0.58, 0.79, 1.0)
			_fill_light.light_energy = 0.56
			_sky_mat.sky_top_color = Color(0.18, 0.56, 0.92)
			_sky_mat.sky_horizon_color = Color(0.86, 0.93, 0.96)
			_env.volumetric_fog_albedo = Color(0.92, 0.95, 0.96)
			_env.volumetric_fog_density = 0.0019
			_env.tonemap_exposure = 1.04
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.32, 0.72, 0.94))
			lantern_energy = 0.35
			lantern_em = 1.0
		TimePhase.SUNSET:
			# Warm luminous golden-vermilion Ghibli twilight streaming off Mt. Fuji
			_sun.rotation_degrees = Vector3(-26.0, -138.0, 0.0)
			_sun.light_color = Color(1.0, 0.66, 0.36)
			_sun.light_energy = 2.25
			_fill_light.light_color = Color(0.72, 0.62, 0.88)
			_fill_light.light_energy = 0.54
			_sky_mat.sky_top_color = Color(0.26, 0.32, 0.68)
			_sky_mat.sky_horizon_color = Color(1.0, 0.68, 0.42)
			_env.volumetric_fog_albedo = Color(1.0, 0.74, 0.50)
			_env.volumetric_fog_density = 0.0028
			_env.tonemap_exposure = 1.05
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.98, 0.64, 0.38))
			lantern_energy = 2.6
			lantern_em = 2.8
		TimePhase.NIGHT:
			_sun.rotation_degrees = Vector3(-34.0, -132.0, 0.0)
			_sun.light_color = Color(0.64, 0.78, 1.0)
			_sun.light_energy = 1.18
			_fill_light.light_color = Color(0.32, 0.44, 0.72)
			_fill_light.light_energy = 0.40
			_sky_mat.sky_top_color = Color(0.08, 0.13, 0.26)
			_sky_mat.sky_horizon_color = Color(0.20, 0.28, 0.48)
			_env.volumetric_fog_albedo = Color(0.26, 0.36, 0.58)
			_env.volumetric_fog_density = 0.0036
			_env.tonemap_exposure = 1.12
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.22, 0.36, 0.62))
			lantern_energy = 4.6
			lantern_em = 4.5
		TimePhase.DAWN:
			_sun.rotation_degrees = Vector3(-26.0, 120.0, 0.0)
			_sun.light_color = Color(1.0, 0.78, 0.54)
			_sun.light_energy = 2.10
			_fill_light.light_color = Color(0.86, 0.76, 0.90)
			_fill_light.light_energy = 0.52
			_sky_mat.sky_top_color = Color(0.32, 0.48, 0.80)
			_sky_mat.sky_horizon_color = Color(1.0, 0.80, 0.66)
			_env.volumetric_fog_albedo = Color(1.0, 0.86, 0.76)
			_env.volumetric_fog_density = 0.0030
			_env.tonemap_exposure = 1.04
			if _water_mat != null:
				_water_mat.set_shader_parameter("sky_reflect_color", Color(0.92, 0.74, 0.68))
			lantern_energy = 1.5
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
	var gs := get_node_or_null("/root/GameSettings")
	var allow_sdfgi: bool = bool(gs.sdfgi_experimental_user_enabled) if gs != null else false

	match preset:
		QualityPreset.LOW:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 0.85
			vp.msaa_3d = Viewport.MSAA_DISABLED
			_env.sdfgi_enabled = false
			_env.ssil_enabled = false
			_env.ssao_enabled = false
			_env.ssr_enabled = false
			_env.volumetric_fog_enabled = false
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", false)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", false)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 0.25
		QualityPreset.MEDIUM:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
			_env.sdfgi_enabled = false
			_env.ssil_enabled = false
			_env.ssao_enabled = true
			_env.ssr_enabled = false
			_env.volumetric_fog_enabled = false
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
				_sobel_mat.set_shader_parameter("outline_thickness", 1.75)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", true)
				_terrain_mat.set_shader_parameter("pom_steps", 6)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 0.50
		QualityPreset.HIGH:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
			_env.sdfgi_enabled = false
			_env.ssil_enabled = false
			_env.ssao_enabled = true
			_env.ssr_enabled = true
			_env.ssr_max_steps = 24
			_env.volumetric_fog_enabled = true
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
				_sobel_mat.set_shader_parameter("outline_thickness", 1.90)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", true)
				_terrain_mat.set_shader_parameter("pom_steps", 8)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 0.75
		QualityPreset.ULTRA_4K:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			_env.sdfgi_enabled = allow_sdfgi
			_env.ssil_enabled = false
			_env.ssao_enabled = true
			_env.ssr_enabled = true
			_env.ssr_max_steps = 32
			_env.volumetric_fog_enabled = true
			if _sobel_mat != null:
				_sobel_mat.set_shader_parameter("enable_ink_pass", _ink_enabled)
				_sobel_mat.set_shader_parameter("outline_thickness", 2.02)
			if _terrain_mat != null:
				_terrain_mat.set_shader_parameter("enable_pom", true)
				_terrain_mat.set_shader_parameter("pom_steps", 10)
			if _sakura_particles != null:
				_sakura_particles.amount_ratio = 1.0


# =============================================================================
# 7. Sumi-Lacquer & Imperial Gold Interactive Gallery Control Bar HUD
# =============================================================================

func _make_lacquer_style(border_alpha: float = 0.88, radius: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.05, 0.08, 0.88)
	s.border_color = Color(0.86, 0.69, 0.32, border_alpha)
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _style_gallery_button(btn: Button, active: bool) -> void:
	var normal := StyleBoxFlat.new()
	var hover := StyleBoxFlat.new()
	var pressed := StyleBoxFlat.new()
	if active:
		normal.bg_color = Color(0.68, 0.46, 0.14, 0.96)
		normal.border_color = Color(1.0, 0.88, 0.48, 1.0)
		hover.bg_color = Color(0.78, 0.54, 0.18, 0.98)
		hover.border_color = Color(1.0, 0.94, 0.66, 1.0)
		pressed.bg_color = Color(0.55, 0.36, 0.10, 1.0)
		pressed.border_color = Color(1.0, 0.86, 0.44, 1.0)
		btn.add_theme_color_override("font_color", Color(0.06, 0.04, 0.05))
		btn.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.04))
	else:
		normal.bg_color = Color(0.11, 0.09, 0.14, 0.90)
		normal.border_color = Color(0.62, 0.50, 0.25, 0.65)
		hover.bg_color = Color(0.20, 0.16, 0.22, 0.96)
		hover.border_color = Color(0.95, 0.78, 0.38, 0.95)
		pressed.bg_color = Color(0.32, 0.22, 0.14, 0.98)
		pressed.border_color = Color(1.0, 0.84, 0.42, 1.0)
		btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.84))
	for sb in [normal, hover, pressed]:
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_size_override("font_size", 13)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "ArenaHUD"
	add_child(_hud_layer)

	var root_ui := Control.new()
	root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root_ui)

	# 1. Top-Left Compact Telemetry Panel
	_perf_panel = PanelContainer.new()
	_perf_panel.position = Vector2(16.0, 16.0)
	_perf_panel.add_theme_stylebox_override("panel", _make_lacquer_style(0.78, 6))
	root_ui.add_child(_perf_panel)

	_perf_label = Label.new()
	_perf_label.add_theme_font_size_override("font_size", 13)
	_perf_label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.85))
	_perf_panel.add_child(_perf_label)

	# 2. Top-Center Sumi-Lacquer Category Filter Bar
	var top_bar_wrap := CenterContainer.new()
	top_bar_wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar_wrap.offset_top = 14.0
	top_bar_wrap.offset_bottom = 66.0
	top_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(top_bar_wrap)

	var cat_panel := PanelContainer.new()
	cat_panel.add_theme_stylebox_override("panel", _make_lacquer_style(0.90, 8))
	top_bar_wrap.add_child(cat_panel)

	var cat_hbox := HBoxContainer.new()
	cat_hbox.add_theme_constant_override("separation", 6)
	cat_panel.add_child(cat_hbox)

	for cat in GALLERY_CATEGORIES:
		var cid: String = str(cat["id"])
		var cnt := 0
		for m in _models:
			if cid == "all" or str(m["category"]) == cid:
				cnt += 1
		var btn := Button.new()
		btn.text = "%s (%d)" % [str(cat["label"]), cnt] if cid == "all" else str(cat["label"])
		btn.focus_mode = Control.FOCUS_NONE
		_style_gallery_button(btn, cid == _active_category)
		btn.pressed.connect(func() -> void: _select_category(cid, true))
		cat_hbox.add_child(btn)
		_cat_buttons[cid] = btn

	# Top-right quick utility buttons (Time-of-day & Main Menu)
	var util_panel := PanelContainer.new()
	util_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	util_panel.offset_left = -265.0
	util_panel.offset_right = -16.0
	util_panel.offset_top = 14.0
	util_panel.offset_bottom = 58.0
	util_panel.add_theme_stylebox_override("panel", _make_lacquer_style(0.82, 6))
	root_ui.add_child(util_panel)

	var util_box := HBoxContainer.new()
	util_box.add_theme_constant_override("separation", 6)
	util_panel.add_child(util_box)

	var time_btn := Button.new()
	time_btn.text = "Время [T]"
	time_btn.focus_mode = Control.FOCUS_NONE
	_style_gallery_button(time_btn, false)
	time_btn.pressed.connect(func() -> void:
		_time_phase = (_time_phase + 1) % 4
		_apply_time_of_day(_time_phase)
		_refresh_hud()
	)
	util_box.add_child(time_btn)

	var menu_btn := Button.new()
	menu_btn.text = "В меню [Esc]"
	menu_btn.focus_mode = Control.FOCUS_NONE
	_style_gallery_button(menu_btn, false)
	menu_btn.pressed.connect(func() -> void:
		if ResourceLoader.exists("res://scenes/main_menu.tscn"):
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	util_box.add_child(menu_btn)

	# 3. Bottom-Center Floating Gallery Focus Inspector + Clickable Animation Trigger Bar
	var bot_wrap := CenterContainer.new()
	bot_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_wrap.offset_top = -152.0
	bot_wrap.offset_bottom = -16.0
	bot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(bot_wrap)

	var gal_panel := PanelContainer.new()
	gal_panel.custom_minimum_size = Vector2(860.0, 122.0)
	gal_panel.add_theme_stylebox_override("panel", _make_lacquer_style(0.92, 10))
	bot_wrap.add_child(gal_panel)

	var gal_vbox := VBoxContainer.new()
	gal_vbox.add_theme_constant_override("separation", 8)
	gal_panel.add_child(gal_vbox)

	# Row 1: [< Предыдущая] | Model Name + Metadata Stats | [Следующая >] | [Авто-облёт] | [Обзор]
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 10)
	gal_vbox.add_child(nav_row)

	var prev_btn := Button.new()
	prev_btn.text = "◀ Предыдущая"
	prev_btn.focus_mode = Control.FOCUS_NONE
	_style_gallery_button(prev_btn, false)
	prev_btn.pressed.connect(func() -> void: _step_focus_model(-1))
	nav_row.add_child(prev_btn)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_child(title_box)

	_model_title_label = Label.new()
	_model_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_model_title_label.add_theme_font_size_override("font_size", 18)
	_model_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.46))
	title_box.add_child(_model_title_label)

	_model_stats_label = Label.new()
	_model_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_model_stats_label.add_theme_font_size_override("font_size", 12)
	_model_stats_label.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78))
	title_box.add_child(_model_stats_label)

	var next_btn := Button.new()
	next_btn.text = "Следующая ▶"
	next_btn.focus_mode = Control.FOCUS_NONE
	_style_gallery_button(next_btn, false)
	next_btn.pressed.connect(func() -> void: _step_focus_model(1))
	nav_row.add_child(next_btn)

	_orbit_btn = Button.new()
	_orbit_btn.focus_mode = Control.FOCUS_NONE
	_orbit_btn.pressed.connect(func() -> void:
		_auto_orbit = not _auto_orbit
		_update_orbit_btn_label()
	)
	nav_row.add_child(_orbit_btn)
	_update_orbit_btn_label()

	var free_btn := Button.new()
	free_btn.text = "Обзор [Home]"
	free_btn.focus_mode = Control.FOCUS_NONE
	_style_gallery_button(free_btn, false)
	free_btn.pressed.connect(_enter_free_overview)
	nav_row.add_child(free_btn)

	# Row 2: Clickable Animation Trigger Bar
	var anim_scroll := ScrollContainer.new()
	anim_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	anim_scroll.custom_minimum_size = Vector2(820.0, 38.0)
	gal_vbox.add_child(anim_scroll)

	_anim_bar_box = HBoxContainer.new()
	_anim_bar_box.add_theme_constant_override("separation", 6)
	_anim_bar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anim_bar_box.alignment = BoxContainer.ALIGNMENT_CENTER
	anim_scroll.add_child(_anim_bar_box)

	# Subtle hotkey hint line
	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.add_theme_color_override("font_color", Color(0.74, 0.70, 0.62))
	gal_vbox.add_child(_info_label)

	_refresh_hud()


func _update_orbit_btn_label() -> void:
	if _orbit_btn == null:
		return
	_orbit_btn.text = "Облёт: ВКЛ [O]" if _auto_orbit else "Облёт: ВЫКЛ [O]"
	_style_gallery_button(_orbit_btn, _auto_orbit)


func _rebuild_focused_model_ui() -> void:
	if _model_title_label == null or _anim_bar_box == null:
		return
	for ch in _anim_bar_box.get_children():
		ch.queue_free()

	if _focused_model_idx < 0 or _focused_model_idx >= _models.size():
		_model_title_label.text = "Галерея 3D-моделей Сэнгоку 4K"
		_model_stats_label.text = "Выберите категорию сверху или нажмите ◀ / ▶"
		return

	var m: Dictionary = _models[_focused_model_idx]
	var clips: Array = m["anim_clips"]
	var cat_label := _category_label_ru(str(m["category"]))
	_model_title_label.text = "%s  [%d / %d]" % [
		str(m["title"]), _focused_filtered_pos + 1, maxi(1, _filtered_indices.size())
	]
	_model_stats_label.text = "Категория: %s  ·  Файл: %s  ·  Меши: %d  ·  Пружины (SpringBone): %d  ·  Анимации: %d" % [
		cat_label, str(m["name"]), int(m["mesh_count"]), int(m["spring_count"]), clips.size()
	]

	if clips.is_empty():
		var static_lbl := Label.new()
		static_lbl.text = "Статичная 4K архитектура / объект природы (без скелетных клипов)"
		static_lbl.add_theme_font_size_override("font_size", 12)
		static_lbl.add_theme_color_override("font_color", Color(0.80, 0.76, 0.66))
		_anim_bar_box.add_child(static_lbl)
		return

	var active_c := str(m["active_clip"])
	for c_var in clips:
		var cname := str(c_var)
		var abtn := Button.new()
		abtn.text = cname
		abtn.focus_mode = Control.FOCUS_NONE
		_style_gallery_button(abtn, cname == active_c)
		abtn.pressed.connect(func() -> void: _play_focused_animation(cname))
		_anim_bar_box.add_child(abtn)


func _refresh_hud() -> void:
	if _perf_label == null or _info_label == null:
		return

	var vp := get_viewport()
	var vp_rid := vp.get_viewport_rid()
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)

	_perf_label.text = (
		"ГАЛЕРЕЯ 4K · %d моделей\n" +
		"FPS: %.0f | GPU: %.2f ms | DC: %d | Prims: %d\n" +
		"VRAM: %.0f MB | Дист.: %.1fm | %s | Тушь: %s"
	) % [
		_spawned_prefab_count, fps, gpu_ms, draw_calls, prims,
		vram_mb, _cam_dist, PHASE_NAMES[_time_phase], "ВКЛ" if _ink_enabled else "ВЫКЛ"
	]

	_info_label.text = "[◀/▶] Модель  ·  [Пробел] След. анимация  ·  [ПКМ/QE] Вращение  ·  [Колесо] Зум  ·  [WASD] Камера  ·  [T] Время  ·  [F2] Графика  ·  [I] Тушь"
