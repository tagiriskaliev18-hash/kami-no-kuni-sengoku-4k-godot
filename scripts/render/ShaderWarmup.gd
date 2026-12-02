extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Vulkan / D3D12 PSO Shader Pre-Warming Scene
# Renders all 5 master shaders (all key variants) + GPUParticles3D materials
# inside the camera frustum for ~0.65s so gameplay runs with ZERO compile hitch.
# =============================================================================

@export_file("*.tscn") var next_scene_path: String = "res://scenes/main_menu.tscn"
@export var warmup_duration: float = 0.65
@export var min_frames: int = 10

const SHADER_PATHS := {
	"master": "res://shaders/okami_comic_master.gdshader",
	"hull": "res://shaders/hero_hull_outline.gdshader",
	"sobel": "res://shaders/sobel_ink_post.gdshader",
	"water": "res://shaders/hokusai_water_4k.gdshader",
	"terrain": "res://shaders/terrain_4k_pom.gdshader",
}

var _elapsed: float = 0.0
var _frame_count: int = 0
var _transitioned: bool = false
var _warmup_stage: Node3D
var _camera: Camera3D
var _progress_bar: ProgressBar
var _status_label: Label


func _ready() -> void:
	_build_environment()
	_build_camera_and_sobel()
	_build_warmup_meshes()
	_build_warmup_particles()
	_build_loading_overlay()


func _process(delta: float) -> void:
	if _transitioned:
		return

	_frame_count += 1
	_elapsed += delta
	var pct := clampf(maxf(_elapsed / maxf(warmup_duration, 0.05), float(_frame_count) / float(maxi(min_frames, 1))), 0.0, 1.0)

	if _progress_bar != null:
		_progress_bar.value = pct * 100.0
	if _status_label != null:
		if pct < 0.35:
			_status_label.text = "Warming Ukiyo-e Master & Hull Outline PSOs..."
		elif pct < 0.70:
			_status_label.text = "Warming 4K POM Terrain, Hokusai Water & Sobel Ink..."
		else:
			_status_label.text = "Warming GPUParticles3D & Entering Sengoku Valley..."

	if _warmup_stage != null:
		_warmup_stage.rotate_y(delta * 1.6)

	if _elapsed >= warmup_duration and _frame_count >= min_frames:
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
	env.background_color = Color(0.08, 0.07, 0.12)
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

	# 1. Master shader variants (opaque, team-color, alpha-scissor foliage+wind, crimson demon, hit-flash)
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

	# 2. Terrain 4K POM shader patch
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

	# 3. Hokusai Water 4K shader patch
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
		Color(1.0, 0.72, 0.84), # Sakura petals
		Color(1.0, 0.42, 0.12), # Dragon fire embers
		Color(0.08, 0.05, 0.14), # Sumi-e ink splashes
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
	bg.color = Color(0.07, 0.055, 0.10, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(620.0, 0.0)
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "KAMI NO KUNI: SENGOKU LEGENDS 4K"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.98, 0.88, 0.62))
	vbox.add_child(title)

	_status_label = Label.new()
	_status_label.text = "Pre-warming Forward+ Vulkan/D3D12 4K Shader PSO Cache..."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
	vbox.add_child(_status_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.custom_minimum_size = Vector2(620.0, 22.0)
	vbox.add_child(_progress_bar)
