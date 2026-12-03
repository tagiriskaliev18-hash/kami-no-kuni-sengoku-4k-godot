extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Cinematic Japanese Key-Art Splash & PSO Warmup
# 1. Immediately sets our custom lacquer seal app icon in the Windows taskbar (replacing Godot!).
# 2. Displays the full-bleed Japanese Ukiyo-e key art describing the entire game with subtle
#    Ken Burns motion, calligraphic title crest, and live shader PSO pre-warming!
# =============================================================================

@export_file("*.tscn") var next_scene_path: String = "res://scenes/main_menu.tscn"
@export var warmup_duration: float = 2.65
@export var min_frames: int = 12

const SHADER_PATHS := {
	"master": "res://shaders/okami_comic_master.gdshader",
	"hull": "res://shaders/hero_hull_outline.gdshader",
	"sobel": "res://shaders/sobel_ink_post.gdshader",
	"water": "res://shaders/hokusai_water_4k.gdshader",
	"terrain": "res://shaders/terrain_4k_pom.gdshader",
}
const SPLASH_ART_PATH := "res://assets/branding/boot_splash_art.png"
const APP_ICON_PATH := "res://assets/branding/app_icon.png"

var _elapsed: float = 0.0
var _frame_count: int = 0
var _transitioned: bool = false
var _skip_requested: bool = false
var _warmup_stage: Node3D
var _camera: Camera3D
var _progress_bar: ProgressBar
var _status_label: Label
var _art_rect: TextureRect
var _fade_overlay: ColorRect
var _effective_dur: float = 2.65


func _ready() -> void:
	_apply_window_taskbar_icon()
	# Fast-path in headless / QA automation runs so test harnesses stay snappy
	var fast_qa := DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_args():
		if arg.begins_with("--qa") or arg == "--bench":
			fast_qa = true
			break
	_effective_dur = 0.55 if fast_qa else maxf(2.4, warmup_duration)

	_build_environment()
	_build_camera_and_sobel()
	_build_warmup_meshes()
	_build_warmup_particles()
	_build_loading_overlay()


func _apply_window_taskbar_icon() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var icon_tex := load(APP_ICON_PATH) as Texture2D
	if icon_tex != null:
		var img := icon_tex.get_image()
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			DisplayServer.set_icon(img)


func _unhandled_input(event: InputEvent) -> void:
	if _elapsed >= 0.85 and _frame_count >= min_frames:
		if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) or \
		   (event is InputEventKey and (event as InputEventKey).pressed):
			_skip_requested = true


func _process(delta: float) -> void:
	if _transitioned:
		return

	_frame_count += 1
	_elapsed += delta
	var pct := clampf(_elapsed / maxf(_effective_dur, 0.1), 0.0, 1.0)

	if _art_rect != null:
		# Graceful slow Ken Burns zoom (1.0 -> 1.045) for a living painting feel!
		var sc := lerpf(1.0, 1.048, smoothstep(0.0, 1.0, pct))
		_art_rect.pivot_offset = _art_rect.size * 0.5
		_art_rect.scale = Vector2(sc, sc)

	if _fade_overlay != null:
		var fade_in_a := 1.0 - smoothstep(0.0, 0.45, _elapsed)
		var fade_out_a := smoothstep(_effective_dur - 0.35, _effective_dur, _elapsed) if not _skip_requested else 1.0
		_fade_overlay.color.a = clampf(maxf(fade_in_a, fade_out_a), 0.0, 1.0)

	if _progress_bar != null:
		_progress_bar.value = pct * 100.0
	if _status_label != null:
		if pct < 0.35:
			_status_label.text = "Пробуждение духов укиё-э и компиляция шейдеров..."
		elif pct < 0.72:
			_status_label.text = "Подготовка долины Сэнгоку, сакуры и вод Хокусая..."
		else:
			_status_label.text = "Вход в мир «Ками но Куни»..."

	if _warmup_stage != null:
		_warmup_stage.rotate_y(delta * 1.6)

	if (_elapsed >= _effective_dur or _skip_requested) and _frame_count >= min_frames:
		_transitioned = true
		var dest := next_scene_path
		var gs := get_node_or_null("/root/GameSettings")
		if gs != null and not str(gs.next_scene).is_empty():
			dest = str(gs.next_scene)
		if ResourceLoader.exists(dest):
			get_tree().change_scene_to_file(dest)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.05, 0.09)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true

	var we := WorldEnvironment.new()
	we.name = "WarmupEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "WarmupSun"
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)


func _build_camera_and_sobel() -> void:
	_camera = Camera3D.new()
	_camera.name = "WarmupCamera"
	add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 1.2, 7.0), Vector3(0.0, 0.8, 0.0), Vector3.UP)

	var sobel_shader := load(SHADER_PATHS["sobel"]) as Shader
	if sobel_shader != null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		quad.flip_faces = true
		var mat := ShaderMaterial.new()
		mat.shader = sobel_shader
		var post_mi := MeshInstance3D.new()
		post_mi.name = "SobelWarmupQuad"
		post_mi.mesh = quad
		post_mi.material_override = mat
		post_mi.extra_cull_margin = 16384.0
		post_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_camera.add_child(post_mi)


func _build_warmup_meshes() -> void:
	_warmup_stage = Node3D.new()
	_warmup_stage.name = "WarmupStage"
	add_child(_warmup_stage)

	var master_shader := load(SHADER_PATHS["master"]) as Shader
	var hull_shader := load(SHADER_PATHS["hull"]) as Shader
	var water_shader := load(SHADER_PATHS["water"]) as Shader
	var terrain_shader := load(SHADER_PATHS["terrain"]) as Shader

	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	var box := BoxMesh.new()
	box.size = Vector3(0.75, 0.75, 0.75)

	if master_shader != null:
		var variants := [
			{ "use_player_color": false, "use_alpha_scissor": false, "wind_sway": false, "crimson_demon_copy": false, "hit_flash": 0.0, "hull": -1 },
			{ "use_player_color": true, "use_alpha_scissor": false, "wind_sway": false, "crimson_demon_copy": false, "hit_flash": 0.0, "hull": 0 },
			{ "use_player_color": false, "use_alpha_scissor": true, "wind_sway": true, "crimson_demon_copy": false, "hit_flash": 0.0, "hull": -1 },
			{ "use_player_color": false, "use_alpha_scissor": false, "wind_sway": false, "crimson_demon_copy": true, "hit_flash": 0.5, "hull": 1 },
			{ "use_player_color": false, "use_alpha_scissor": false, "wind_sway": false, "crimson_demon_copy": false, "hit_flash": 1.0, "hull": 2 },
		]
		for i in range(variants.size()):
			var v: Dictionary = variants[i]
			var mat := ShaderMaterial.new()
			mat.shader = master_shader
			mat.set_shader_parameter("use_player_color", v["use_player_color"])
			mat.set_shader_parameter("use_alpha_scissor", v["use_alpha_scissor"])
			mat.set_shader_parameter("wind_sway", v["wind_sway"])
			mat.set_shader_parameter("crimson_demon_copy", v["crimson_demon_copy"])
			mat.set_shader_parameter("hit_flash", v["hit_flash"])
			if int(v["hull"]) >= 0 and hull_shader != null:
				var hm := ShaderMaterial.new()
				hm.shader = hull_shader
				hm.set_shader_parameter("highlight_mode", int(v["hull"]))
				mat.next_pass = hm

			var mi := MeshInstance3D.new()
			mi.name = "WarmupMaster_%d" % i
			mi.mesh = sphere if i % 2 == 0 else box
			mi.material_override = mat
			mi.position = Vector3(-2.4 + float(i) * 1.2, 1.35, 0.0)
			_warmup_stage.add_child(mi)

	if terrain_shader != null:
		var plane := PlaneMesh.new()
		plane.size = Vector2(5.0, 5.0)
		var tmat := ShaderMaterial.new()
		tmat.shader = terrain_shader
		tmat.set_shader_parameter("enable_pom", true)
		var tmi := MeshInstance3D.new()
		tmi.name = "WarmupTerrainPOM"
		tmi.mesh = plane
		tmi.material_override = tmat
		tmi.position = Vector3(0.0, 0.0, 0.0)
		_warmup_stage.add_child(tmi)

	if water_shader != null:
		var wplane := PlaneMesh.new()
		wplane.size = Vector2(4.0, 4.0)
		var wmat := ShaderMaterial.new()
		wmat.shader = water_shader
		var wmi := MeshInstance3D.new()
		wmi.name = "WarmupHokusaiWater"
		wmi.mesh = wplane
		wmi.material_override = wmat
		wmi.position = Vector3(0.0, 0.25, 1.2)
		_warmup_stage.add_child(wmi)


func _build_warmup_particles() -> void:
	var colors := [
		Color(1.0, 0.72, 0.84),
		Color(1.0, 0.42, 0.12),
		Color(0.08, 0.05, 0.14),
	]
	for idx in range(colors.size()):
		var p := GPUParticles3D.new()
		p.name = "WarmupParticles_%d" % idx
		p.amount = 16
		p.lifetime = 0.8
		p.emitting = true
		p.position = Vector3(-1.4 + float(idx) * 1.4, 2.2, 0.2)

		var pmat := ParticleProcessMaterial.new()
		pmat.direction = Vector3(0.0, 1.0, 0.0)
		pmat.initial_velocity_min = 0.5
		pmat.initial_velocity_max = 1.6
		pmat.gravity = Vector3(0.0, -2.5, 0.0)
		pmat.color = colors[idx]
		p.process_material = pmat

		var draw_mesh := QuadMesh.new()
		draw_mesh.size = Vector2(0.14, 0.14)
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		dmat.albedo_color = colors[idx]
		draw_mesh.material = dmat
		p.draw_pass_1 = draw_mesh
		_warmup_stage.add_child(p)


func _build_loading_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "LoadingCurtain"
	layer.layer = 10
	add_child(layer)

	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.045, 0.075, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)

	# Full-bleed Japanese Ukiyo-e Key Art Splash!
	var splash_tex := load(SPLASH_ART_PATH) as Texture2D
	if splash_tex != null:
		_art_rect = TextureRect.new()
		_art_rect.name = "JapaneseSplashKeyArt"
		_art_rect.texture = splash_tex
		_art_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		layer.add_child(_art_rect)

	# Bottom dark lacquer gradient strip for crisp title & progress legibility without covering the art!
	var bot_grad := TextureRect.new()
	bot_grad.anchor_left = 0.0
	bot_grad.anchor_right = 1.0
	bot_grad.anchor_top = 0.64
	bot_grad.anchor_bottom = 1.0
	bot_grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var gtex := GradientTexture2D.new()
	gtex.width = 4; gtex.height = 128
	gtex.fill_from = Vector2(0.5, 0.0); gtex.fill_to = Vector2(0.5, 1.0)
	var gr := Gradient.new()
	gr.set_offset(0, 0.0); gr.set_color(0, Color(0.04, 0.032, 0.055, 0.0))
	gr.add_point(0.45, Color(0.04, 0.032, 0.055, 0.72))
	gr.set_offset(gr.get_point_count() - 1, 1.0); gr.set_color(gr.get_point_count() - 1, Color(0.035, 0.028, 0.048, 0.96))
	gtex.gradient = gr
	bot_grad.texture = gtex
	layer.add_child(bot_grad)

	var bot_box := VBoxContainer.new()
	bot_box.anchor_left = 0.5
	bot_box.anchor_right = 0.5
	bot_box.anchor_top = 1.0
	bot_box.anchor_bottom = 1.0
	bot_box.offset_left = -420.0
	bot_box.offset_right = 420.0
	bot_box.offset_top = -172.0
	bot_box.offset_bottom = -28.0
	bot_box.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_box.add_theme_constant_override("separation", 8)
	layer.add_child(bot_box)

	var title := Label.new()
	title.text = "KAMI NO KUNI · 神の国"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.99, 0.89, 0.60))
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.04, 0.92))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	bot_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Sengoku Legends 4K  ·  Путь Света Кицунэ и Пламя Они"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	subtitle.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.90))
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	bot_box.add_child(subtitle)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(560.0, 10.0)
	_progress_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.08, 0.065, 0.10, 0.88)
	pb_bg.border_color = Color(0.84, 0.66, 0.28, 0.85)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(5)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.96, 0.76, 0.26, 0.96)
	pb_fill.set_corner_radius_all(4)
	_progress_bar.add_theme_stylebox_override("background", pb_bg)
	_progress_bar.add_theme_stylebox_override("fill", pb_fill)
	bot_box.add_child(_progress_bar)

	_status_label = Label.new()
	_status_label.text = "Пробуждение духов укиё-э и компиляция шейдеров..."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.86, 0.80, 0.68))
	bot_box.add_child(_status_label)

	# Smooth fade-in / fade-out velvet curtain
	_fade_overlay = ColorRect.new()
	_fade_overlay.color = Color(0.03, 0.025, 0.045, 1.0)
	_fade_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade_overlay)
