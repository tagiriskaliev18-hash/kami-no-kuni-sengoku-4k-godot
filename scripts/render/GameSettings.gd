extends Node

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Global Match Config & 4K Graphics Presets
# Autoload singleton ("GameSettings")
# Matches TZ Section 6.2 verbatim for Presets 0..3 (Low / Medium / High / Ultra 4K)
# Supports CLI flags: --mode=, --civ=, --players=, --preset=, --reveal, --night,
#                     --screenshot=<abs_path>, --shot-frame=<N>, --res=<W>x<H>
# =============================================================================

signal graphics_preset_changed(preset_index: int)
signal audio_settings_changed()
signal perf_overlay_changed(enabled: bool)
signal language_changed(lang: String)

const SETTINGS_CFG_PATH := "user://settings.cfg"

enum GraphicsPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
	ULTRA_4K = 3,
}

const PRESET_SPECS := [
	{
		"index": 0,
		"name": "Low",
		"name_ru": "Низкие",
		"scaling_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"scaling_scale": 0.75,
		"fsr_sharpness": 0.28,
		"msaa": Viewport.MSAA_DISABLED,
		"shadow_size": 1024,
		"shadow_splits": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_max_dist": 55.0,
		"sdfgi": false,
		"sdfgi_min_cell_size": 0.80,
		"sdfgi_cascades": 3,
		"ssr": false,
		"ssr_max_steps": 12,
		"ssil": false,
		"ssao": false,
		"volumetric_fog": false,
		"volumetric_fog_length": 110.0,
		"volumetric_fog_gi_inject": 0.0,
		"god_rays": false,
		"sobel_ink": false,
		"pom_enabled": false,
		"pom_steps": 4,
		"water_refraction": 0.0,
		"grass_ratio": 0.20,
		"sakura_count": 90,
		"vfx_particle_scale": 0.50,
	},
	{
		"index": 1,
		"name": "Medium",
		"name_ru": "Средние",
		"scaling_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"scaling_scale": 0.92,
		"fsr_sharpness": 0.22,
		"msaa": Viewport.MSAA_DISABLED,
		"shadow_size": 2048,
		"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_max_dist": 85.0,
		"sdfgi": false,
		"sdfgi_min_cell_size": 0.72,
		"sdfgi_cascades": 3,
		"ssr": false,
		"ssr_max_steps": 16,
		"ssil": false,
		"ssao": false,
		"volumetric_fog": false,
		"volumetric_fog_length": 130.0,
		"volumetric_fog_gi_inject": 0.0,
		"god_rays": false,
		"sobel_ink": true,
		"pom_enabled": false,
		"pom_steps": 4,
		"water_refraction": 0.014,
		"grass_ratio": 0.38,
		"sakura_count": 180,
		"vfx_particle_scale": 0.75,
	},
	{
		"index": 2,
		"name": "High",
		"name_ru": "Высокие",
		"scaling_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"scaling_scale": 1.0,
		"fsr_sharpness": 0.22,
		"msaa": Viewport.MSAA_2X,
		"shadow_size": 2048,
		"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"shadow_max_dist": 105.0,
		"sdfgi": false,
		"sdfgi_min_cell_size": 0.65,
		"sdfgi_cascades": 4,
		"ssr": false,
		"ssr_max_steps": 16,
		"ssil": false,
		"ssao": true,
		"volumetric_fog": true,
		"volumetric_fog_length": 145.0,
		"volumetric_fog_gi_inject": 0.0,
		"god_rays": true,
		"sobel_ink": true,
		"pom_enabled": true,
		"pom_steps": 4,
		"water_refraction": 0.020,
		"grass_ratio": 0.56,
		"sakura_count": 320,
		"vfx_particle_scale": 0.90,
	},
	{
		"index": 3,
		"name": "Ultra",
		"name_ru": "Ультра",
		"scaling_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"scaling_scale": 1.0,
		"fsr_sharpness": 0.18,
		"msaa": Viewport.MSAA_2X,
		"shadow_size": 3072,
		"shadow_splits": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"shadow_max_dist": 125.0,
		"sdfgi": false,
		"sdfgi_min_cell_size": 0.48,
		"sdfgi_cascades": 4,
		"ssr": false,
		"ssr_max_steps": 24,
		"ssil": false,
		"ssao": true,
		"volumetric_fog": true,
		"volumetric_fog_length": 165.0,
		"volumetric_fog_gi_inject": 0.0,
		"god_rays": true,
		"sobel_ink": true,
		"pom_enabled": true,
		"pom_steps": 5,
		"water_refraction": 0.024,
		"grass_ratio": 0.74,
		"sakura_count": 460,
		"vfx_particle_scale": 1.0,
	},
]

# Match configuration
var player_civ: String = "oda"
var player_count: int = 2
var difficulty: String = "normal"
var mode: String = "skirmish" # "skirmish" | "training" | "StressTest400"
var seed: int = 1337
var seed_explicit: bool = false
var reveal_map: bool = false
var start_at_night: bool = false
var team_alliances: PackedInt32Array = PackedInt32Array()
var slot_civs: PackedStringArray = PackedStringArray()
var diplomacy_mode: bool = false
var target_scene: String = "res://scenes/main_battlefield.tscn"
var next_scene: String = "res://scenes/main_menu.tscn"

# Graphics & post-processing settings (Default: High Native 100% Crisp + MSAA 2X — 2x-3x faster, ZERO SDFGI squares!)
var graphics_preset: int = GraphicsPreset.HIGH
var sobel_ink_user_enabled: bool = true
var rtx_gi_user_enabled: bool = true
var sdfgi_experimental_user_enabled: bool = false
var fsr2_upscale_user_enabled: bool = false
var show_perf_overlay: bool = false
var hud_bottom_height: float = 196.0

# Audio & Language settings
var master_volume: float = 0.82
var sfx_volume: float = 0.85
var music_volume: float = 0.55
var muted: bool = false
var language: String = "ru" # "ru" | "en" (auto-detected from OS locale on first launch)
var _language_explicit: bool = false

# Universal QA screenshot & resolution CLI support
var screenshot_path: String = ""
var shot_frame: int = 140
var qa_cam_dist: float = -1.0
var qa_cam_pitch: float = -1.0
var qa_focus_target: String = "" # "" | "kitsune" | "units" | "wolf"
var qa_open_karma: bool = false
var _shot_frame_counter: int = 0
var _shot_capturing: bool = false

var _icon_cache: Dictionary = {}


func _ready() -> void:
	_init_language_from_os_or_config()
	_parse_cmdline_args()
	TranslationServer.set_locale(language)
	if not seed_explicit and screenshot_path.is_empty():
		randomize_seed()
	Engine.max_fps = 0
	if DisplayServer.get_name() != "headless":
		var icon_tex := load("res://assets/branding/app_icon.png") as Texture2D
		if icon_tex != null:
			var icon_img := icon_tex.get_image()
			if icon_img != null and not icon_img.is_empty():
				if icon_img.is_compressed():
					icon_img.decompress()
				DisplayServer.set_icon(icon_img)
		var force_windowed: bool = "--windowed" in OS.get_cmdline_args() or "--windowed" in OS.get_cmdline_user_args()
		if not force_windowed and screenshot_path.is_empty():
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		var win_mode := DisplayServer.window_get_mode()
		if win_mode == DisplayServer.WINDOW_MODE_WINDOWED or win_mode == DisplayServer.WINDOW_MODE_MAXIMIZED or win_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or win_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)
	var vp := get_viewport()
	if vp != null:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)


func _unhandled_input(event: InputEvent) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_F11 or (ke.keycode == KEY_ENTER and ke.alt_pressed):
			var cur := DisplayServer.window_get_mode()
			if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if screenshot_path.is_empty() or _shot_capturing:
		return
	_shot_frame_counter += 1
	if _shot_frame_counter >= shot_frame:
		_shot_capturing = true
		_capture_screenshot_and_quit()


func _capture_screenshot_and_quit() -> void:
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	if vp != null:
		var img := vp.get_texture().get_image()
		if img != null:
			var dir_path := screenshot_path.get_base_dir()
			if not dir_path.is_empty():
				DirAccess.make_dir_recursive_absolute(dir_path)
			img.save_png(screenshot_path)
		var vp_rid := vp.get_viewport_rid()
		var fps := Performance.get_monitor(Performance.TIME_FPS)
		var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
		print("[QA_SHOT path=%s FPS=%.1f GpuMs=%.2f CpuMs=%.2f DrawCalls=%d Prims=%d VRAM=%.1fMB]" % [
			screenshot_path, fps, gpu_ms, cpu_ms, dc, prims, vram
		])
	get_tree().quit(0)


func _parse_cmdline_args() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg == "--stress-test" or arg == "--mode=StressTest400":
			configure_stress_test()
		elif arg.begins_with("--mode="):
			mode = arg.substr(7)
			if mode == "StressTest400":
				configure_stress_test()
		elif arg.begins_with("--civ="):
			player_civ = arg.substr(6)
		elif arg.begins_with("--players="):
			player_count = clampi(int(arg.substr(10)), 2, 6)
		elif arg == "--diplomacy":
			diplomacy_mode = true
		elif arg.begins_with("--difficulty="):
			difficulty = arg.substr(13)
		elif arg.begins_with("--seed="):
			seed = int(arg.substr(7))
			seed_explicit = true
		elif arg == "--reveal":
			reveal_map = true
		elif arg == "--night":
			start_at_night = true
		elif arg.begins_with("--preset="):
			graphics_preset = clampi(int(arg.substr(9)), 0, 3)
		elif arg.begins_with("--screenshot="):
			screenshot_path = arg.substr(13).strip_edges().trim_prefix("\"").trim_suffix("\"")
		elif arg.begins_with("--shot-frame="):
			shot_frame = maxi(10, int(arg.substr(13)))
		elif arg.begins_with("--cam-dist="):
			qa_cam_dist = clampf(float(arg.substr(11)), 5.0, 95.0)
		elif arg.begins_with("--cam-pitch="):
			qa_cam_pitch = clampf(float(arg.substr(12)), 0.18, 1.25)
		elif arg.begins_with("--focus="):
			qa_focus_target = arg.substr(8).strip_edges().to_lower()
		elif arg == "--open-karma":
			qa_open_karma = true
		elif arg.begins_with("--lang="):
			var lcode := arg.substr(7).strip_edges().to_lower()
			if lcode == "en" or lcode == "ru":
				language = lcode
				_language_explicit = true
		elif arg.begins_with("--res="):
			var parts := arg.substr(6).to_lower().split("x")
			if parts.size() == 2:
				var rw := clampi(int(parts[0]), 640, 7680)
				var rh := clampi(int(parts[1]), 480, 4320)
				var win := get_window()
				if win != null:
					win.mode = Window.MODE_WINDOWED
					win.size = Vector2i(rw, rh)


func randomize_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	seed = rng.randi_range(1000, 9999999)
	return seed


func configure_stress_test() -> void:
	mode = "StressTest400"
	player_count = 4
	difficulty = "normal"
	reveal_map = true
	start_at_night = true
	target_scene = "res://scenes/main_battlefield.tscn"


func get_preset_spec(idx: int = -1) -> Dictionary:
	var p := graphics_preset if idx < 0 else clampi(idx, 0, PRESET_SPECS.size() - 1)
	return PRESET_SPECS[p]


func set_graphics_preset(preset_index: int) -> void:
	var clamped := clampi(preset_index, 0, PRESET_SPECS.size() - 1)
	if clamped == graphics_preset:
		graphics_preset_changed.emit(graphics_preset)
		return
	graphics_preset = clamped
	graphics_preset_changed.emit(graphics_preset)


func set_sobel_ink_enabled(enabled: bool) -> void:
	sobel_ink_user_enabled = enabled
	graphics_preset_changed.emit(graphics_preset)


func set_rtx_gi_enabled(enabled: bool) -> void:
	rtx_gi_user_enabled = enabled
	graphics_preset_changed.emit(graphics_preset)


func set_sdfgi_experimental_enabled(enabled: bool) -> void:
	sdfgi_experimental_user_enabled = enabled
	graphics_preset_changed.emit(graphics_preset)


func set_fsr2_upscale_enabled(enabled: bool) -> void:
	fsr2_upscale_user_enabled = enabled
	graphics_preset_changed.emit(graphics_preset)


func set_show_perf_overlay(enabled: bool) -> void:
	show_perf_overlay = enabled
	perf_overlay_changed.emit(enabled)


func set_audio_settings(p_master: float, p_sfx: float, p_muted: bool, p_music: float = -1.0) -> void:
	master_volume = clampf(p_master, 0.0, 1.0)
	sfx_volume = clampf(p_sfx, 0.0, 1.0)
	muted = p_muted
	if p_music >= 0.0:
		music_volume = clampf(p_music, 0.0, 1.0)
	_save_user_settings()
	audio_settings_changed.emit()


static func detect_system_language() -> String:
	var loc := OS.get_locale_language().to_lower()
	if loc in ["ru", "uk", "be", "kk", "ky"]:
		return "ru"
	return "en"


func _init_language_from_os_or_config() -> void:
	language = detect_system_language()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_CFG_PATH) == OK:
		var saved_lang := str(cfg.get_value("general", "language", "")).to_lower()
		if saved_lang == "ru" or saved_lang == "en":
			language = saved_lang
			_language_explicit = true
		master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music", music_volume)), 0.0, 1.0)
		muted = bool(cfg.get_value("audio", "muted", muted))


func _save_user_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_CFG_PATH)
	cfg.set_value("general", "language", language)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS_CFG_PATH)


func set_language(lang_code: String) -> void:
	var norm := "en" if lang_code.to_lower().begins_with("en") else "ru"
	_language_explicit = true
	if language == norm:
		_save_user_settings()
		return
	language = norm
	TranslationServer.set_locale(language)
	_save_user_settings()
	language_changed.emit(language)


func is_english() -> bool:
	return language == "en"


func get_grass_ratio() -> float:
	return float(get_preset_spec()["grass_ratio"])


func get_sakura_count() -> int:
	return int(get_preset_spec()["sakura_count"])


func get_vfx_particle_scale() -> float:
	return float(get_preset_spec()["vfx_particle_scale"])


func apply_to_scene(
	viewport: Viewport,
	env: Environment = null,
	sun: DirectionalLight3D = null,
	sobel_mat: ShaderMaterial = null,
	terrain_mat: ShaderMaterial = null,
	water_mat: ShaderMaterial = null
) -> void:
	var spec := get_preset_spec()

	if viewport != null:
		if fsr2_upscale_user_enabled:
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			viewport.scaling_3d_scale = 0.77 if graphics_preset >= GraphicsPreset.HIGH else float(spec["scaling_scale"])
			viewport.fsr_sharpness = float(spec.get("fsr_sharpness", 0.22))
			viewport.msaa_3d = Viewport.MSAA_DISABLED
		else:
			viewport.scaling_3d_mode = int(spec["scaling_mode"]) as Viewport.Scaling3DMode
			viewport.scaling_3d_scale = float(spec["scaling_scale"])
			viewport.fsr_sharpness = float(spec.get("fsr_sharpness", 0.22))
			viewport.msaa_3d = int(spec["msaa"]) as Viewport.MSAA
		RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)

	RenderingServer.directional_shadow_atlas_set_size(int(spec["shadow_size"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(spec["shadow_quality"]) as RenderingServer.ShadowQuality)

	if sun != null:
		sun.directional_shadow_mode = int(spec["shadow_splits"]) as DirectionalLight3D.ShadowMode
		sun.directional_shadow_max_distance = float(spec["shadow_max_dist"])
		sun.light_volumetric_fog_energy = 2.35 if (bool(spec["god_rays"]) and rtx_gi_user_enabled) else 0.0

	if env != null:
		# SDFGI is strictly opt-in experimental so grass/terrain NEVER exhibits blocky voxel squares or cascade seams!
		var use_sdfgi := sdfgi_experimental_user_enabled and rtx_gi_user_enabled
		env.sdfgi_enabled = use_sdfgi
		env.sdfgi_cascades = int(spec.get("sdfgi_cascades", 4))
		env.sdfgi_min_cell_size = float(spec["sdfgi_min_cell_size"])
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.55
		env.sdfgi_energy = 0.92
		env.ssr_enabled = bool(spec["ssr"]) and rtx_gi_user_enabled
		env.ssr_max_steps = int(spec.get("ssr_max_steps", 24))
		env.ssr_fade_in = 0.18
		env.ssr_fade_out = 1.8
		env.ssr_depth_tolerance = 0.25
		env.ssil_enabled = bool(spec["ssil"])
		env.ssao_enabled = bool(spec["ssao"])
		env.volumetric_fog_enabled = bool(spec["volumetric_fog"]) and (rtx_gi_user_enabled or graphics_preset >= 1)
		env.volumetric_fog_length = float(spec["volumetric_fog_length"])
		env.volumetric_fog_gi_inject = 0.85 if use_sdfgi else 0.0
		env.volumetric_fog_temporal_reprojection_enabled = true

	if sobel_mat != null:
		var ink_on := bool(spec["sobel_ink"]) and sobel_ink_user_enabled
		sobel_mat.set_shader_parameter("enable_ink_pass", ink_on)
		sobel_mat.set_shader_parameter("outline_thickness", 2.02 if graphics_preset == GraphicsPreset.ULTRA_4K else 1.90)

	if terrain_mat != null:
		terrain_mat.set_shader_parameter("enable_pom", bool(spec["pom_enabled"]))
		terrain_mat.set_shader_parameter("pom_steps", int(spec["pom_steps"]))

	if water_mat != null:
		water_mat.set_shader_parameter("refraction_strength", float(spec["water_refraction"]))


func resolve_icon_path(icon_path: String) -> String:
	if icon_path.is_empty():
		return ""
	if icon_path.begins_with("res://"):
		return icon_path
	if icon_path.begins_with("icons/"):
		return "res://assets/" + icon_path
	return "res://assets/icons/" + icon_path


func load_icon(icon_path: String) -> Texture2D:
	if icon_path.is_empty():
		return null
	if _icon_cache.has(icon_path):
		return _icon_cache[icon_path] as Texture2D
	var full := resolve_icon_path(icon_path)
	var tex: Texture2D = null
	if not full.is_empty() and ResourceLoader.exists(full):
		tex = ResourceLoader.load(full) as Texture2D
	_icon_cache[icon_path] = tex
	return tex
