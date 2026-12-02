extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Miyazaki × Vagabond × Ghost of Tsushima
# Living Sunlit Golden-Morning 3D Sanctuary & Dedicated-Page Main Menu
# - 85% open sunlit Miyazaki golden-morning valley (cerulean sky, cumulus clouds,
#   snow-capped Mount Fuji, Vermilion Torii, Sakura, Clan Samurai + live Banner,
#   Amaterasu Sun Wolf & soaring Dragon Kansai)
# - Strict Dedicated Page Navigation:
#     HOME (floating left title + 5 clean items ONLY)
#     -> SKIRMISH Setup Washi Scroll Page (HOME hidden!)
#     -> TRAINING Setup Washi Scroll Page (HOME hidden!)
#     -> MULTIPLAYER Lobby Page (HOME hidden!)
#     -> SETTINGS Page with Diagnostics (HOME hidden!)
# - Zero parenthetical clutter, zero boxy overlays, crisp Palatino + Yu Gothic!
# =============================================================================

enum MenuPage {
	HOME,
	SKIRMISH,
	TRAINING,
	MULTIPLAYER,
	SETTINGS,
}

const MULTIPLAYER_LOBBY_SCRIPT := preload("res://scripts/net/MultiplayerLobbyModal.gd")

const CLAN_DEFS := [
	{
		"key": "oda", "name": "Клан Ода", "short": "Ода", "kanji": "織田", "color": "#c93126",
		"icon": "icons/civ_oda.png", "unit_icon": "icons/unit_oda_tanegashima.png",
		"unique": "Залповый стрелок Ода — двойной залп тэппо",
		"bonuses": "Асигару дешевле на 20%  ·  Стрелки +15% к урону  ·  Кузницы на 15% быстрее"
	},
	{
		"key": "takeda", "name": "Клан Такэда", "short": "Такэда", "kanji": "武田", "color": "#d97724",
		"icon": "icons/civ_takeda.png", "unit_icon": "icons/unit_takeda_akazonae.png",
		"unique": "Алый всадник Акадзонаэ — огненный натиск",
		"bonuses": "Конница +20% здоровья и +10% скорости  ·  Фермы дешевле на 25%  ·  Дух +15%"
	},
	{
		"key": "tokugawa", "name": "Клан Токугава", "short": "Токугава", "kanji": "徳川", "color": "#2458a8",
		"icon": "icons/civ_tokugawa.png", "unit_icon": "icons/unit_tokugawa_hatamoto.png",
		"unique": "Страж Хатамото — элитная броня и аура защиты",
		"bonuses": "Прочность зданий растёт с эпохой  ·  Добыча камня +20%  ·  Святилища +25% духа"
	},
	{
		"key": "iga", "name": "Клан Ига", "short": "Ига", "kanji": "伊賀", "color": "#6b38ab",
		"icon": "icons/civ_iga.png", "unit_icon": "icons/unit_iga_jonin.png",
		"unique": "Дзёнин Ига — веер ядовитых кунаев",
		"bonuses": "Пехота быстрее на 12%  ·  Золото за каждого поверженного  ·  Быстрый рывок"
	},
	{
		"key": "uesugi", "name": "Клан Уэсуги", "short": "Уэсуги", "kanji": "上杉", "color": "#1f7a73",
		"icon": "icons/civ_uesugi.png", "unit_icon": "icons/unit_uesugi_yamabushi.png",
		"unique": "Оммёдзи Ямабуси — духовные взрывы и исцеление",
		"bonuses": "Самураи и монахи +15% здоровья  ·  Силы Кисти дешевле на 15%  ·  Дух в бою"
	},
]

var _cam: Camera3D
var _cam_time: float = 0.0
var _cam_look_x: float = -1.35
var _cam_look_x_target: float = -1.35
var _env: Environment
var _sun: DirectionalLight3D
var _sobel_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _sakura: GPUParticles3D
var _lantern_lights: Array[OmniLight3D] = []

# Live 3D animated sanctuary actors & clouds
var _dragon_shiro: Node3D
var _samurai_guard: Node3D
var _samurai_clan_mats: Array[ShaderMaterial] = []
var _banner_cloth: MeshInstance3D
var _banner_mat: StandardMaterial3D
var _wolf_guard: Node3D
var _cloud_ribbons: Array[Dictionary] = []

# Dedicated Page Roots (STRICT single-page display — never stacked!)
var _ui_layer: CanvasLayer
var _ui_root: Control
var _home_page: Control
var _skirmish_page: Control
var _training_page: Control
var _settings_modal: SettingsModal
var _mp_lobby: Control
var _active_page: int = MenuPage.HOME

# Shared selection state synced across Skirmish & Training setup pages
var _selected_civ: String = "oda"
var _skirmish_clan_btns: Dictionary = {}
var _training_clan_btns: Dictionary = {}
var _skirmish_unit_icon: TextureRect
var _skirmish_clan_title: Label
var _skirmish_clan_unique: Label
var _skirmish_clan_bonuses: Label
var _training_unit_icon: TextureRect
var _training_clan_title: Label
var _training_clan_unique: Label
var _training_clan_bonuses: Label

# Skirmish parameters
var _diff_opt: OptionButton
var _players_opt: OptionButton
var _reveal_check: CheckBox


func _ready() -> void:
	# Clean up any stale multiplayer session when returning to Main Menu
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		nm.leave_room()

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		_selected_civ = str(gs.player_civ)
		if gs.has_signal("graphics_preset_changed"):
			gs.graphics_preset_changed.connect(_on_graphics_preset_changed)

	_build_3d_diorama()
	_build_menu_ui()
	_apply_preset()
	_refresh_clan_visuals()

	# Check QA CLI flags (--open-scroll / --open-training / --open-settings)
	var start_page := MenuPage.HOME
	for arg in OS.get_cmdline_user_args():
		if arg == "--open-scroll":
			start_page = MenuPage.SKIRMISH
		elif arg == "--open-training":
			start_page = MenuPage.TRAINING
		elif arg == "--open-settings":
			start_page = MenuPage.SETTINGS
	_switch_page(start_page, true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _active_page == MenuPage.SKIRMISH or _active_page == MenuPage.TRAINING:
				_play_click()
				_switch_page(MenuPage.HOME)
				get_viewport().set_input_as_handled()
			elif _active_page == MenuPage.MULTIPLAYER and _mp_lobby != null and _mp_lobby.visible:
				_play_click()
				if _mp_lobby.has_method("close_modal"):
					_mp_lobby.close_modal()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_cam_time += delta
	_cam_look_x = lerpf(_cam_look_x, _cam_look_x_target, clampf(delta * 4.2, 0.0, 1.0))

	if _cam != null:
		# Graceful living camera breathing over the sunlit Miyazaki sanctuary
		var yaw := sin(_cam_time * 0.14) * 0.24 + 0.08
		var r := 16.2 + sin(_cam_time * 0.10) * 0.65
		var cam_y := 3.45 + sin(_cam_time * 0.18) * 0.22
		_cam.position = Vector3(sin(yaw) * r, cam_y, cos(yaw) * r)
		_cam.look_at(Vector3(_cam_look_x, 2.75, -0.8), Vector3.UP)

	if _water_mat != null:
		_water_mat.set_shader_parameter("sim_time", _cam_time)

	for i in range(_lantern_lights.size()):
		var lt := _lantern_lights[i]
		if is_instance_valid(lt):
			lt.light_energy = 1.65 + 0.30 * sin(_cam_time * 5.8 + float(i) * 2.1)

	# Soaring figure-eight flight for Dragon Kansai & Shiro across the golden morning sky
	if is_instance_valid(_dragon_shiro):
		var w := 0.28
		var t := _cam_time * w + 0.85
		var pos := _eval_dragon_path(t)
		var pos_next := _eval_dragon_path(t + 0.04)
		var vel := (pos_next - pos) / 0.04
		var pos_prev := _eval_dragon_path(t - 0.04)
		var acc := (pos_next - pos * 2.0 + pos_prev) / (0.04 * 0.04)

		_dragon_shiro.position = pos
		if vel.length_squared() > 0.0001:
			var yaw_d := atan2(vel.x, vel.z)
			var horiz := maxf(0.1, Vector2(vel.x, vel.z).length())
			var pitch_d := clampf(-atan2(vel.y, horiz) * 0.55, -0.26, 0.26)
			var right_xz := Vector2(cos(yaw_d), -sin(yaw_d))
			var lat_acc := right_xz.dot(Vector2(acc.x, acc.z))
			var roll_d := clampf(lat_acc * 0.18, -0.38, 0.38)
			_dragon_shiro.rotation = Vector3(pitch_d, yaw_d, roll_d)

	# Gentle morning breeze fluttering on the Clan Nobori war banner beside the Samurai
	if is_instance_valid(_banner_cloth):
		_banner_cloth.rotation.y = 0.30 + sin(_cam_time * 2.5) * 0.14 + sin(_cam_time * 4.9) * 0.05
		_banner_cloth.rotation.z = sin(_cam_time * 3.0 + 0.6) * 0.05

	# Slow sunlit cumulus cloud drift across the valley horizon
	for cdict in _cloud_ribbons:
		var cnode: Node3D = cdict["node"]
		if is_instance_valid(cnode):
			var base_x: float = float(cdict["base_x"])
			var spd: float = float(cdict["speed"])
			var span: float = float(cdict["span"])
			var phase: float = float(cdict["phase"])
			cnode.position.x = base_x + sin(_cam_time * spd + phase) * span
			cnode.position.y = float(cdict["base_y"]) + cos(_cam_time * spd * 1.3 + phase) * 0.24


func _eval_dragon_path(t: float) -> Vector3:
	var x := 0.8 + sin(t) * 6.2
	var z := -8.6 + sin(t * 2.0) * 2.6
	var y := 4.85 + cos(t * 2.0) * 0.62 + sin(t * 3.0) * 0.16
	return Vector3(x, y, z)


# =============================================================================
# 1. Sunlit Miyazaki Golden-Morning 3D Sanctuary Diorama
# =============================================================================

func _build_3d_diorama() -> void:
	# Luminous Miyazaki Studio-Ghibli Cerulean Sky Shader (zenith #4B93D6 -> sky-cyan #9ED2F2 -> golden-ivory horizon #F9E8C8)
	var sky_shader := Shader.new()
	sky_shader.code = """
shader_type sky;

uniform vec3 zenith_col : source_color = vec3(0.22, 0.50, 0.84);
uniform vec3 mid_sky_col : source_color = vec3(0.38, 0.68, 0.90);
uniform vec3 cyan_band_col : source_color = vec3(0.62, 0.82, 0.95);
uniform vec3 horizon_gold_col : source_color = vec3(0.98, 0.91, 0.78);
uniform vec3 ground_col : source_color = vec3(0.24, 0.48, 0.72);
uniform vec3 sun_dir = vec3(0.42, 0.34, -0.84);

void sky() {
	float y = EYEDIR.y;
	vec3 col;
	if (y >= 0.0) {
		// Horizon golden-ivory glow -> sunlit sky-cyan -> vibrant Miyazaki cerulean zenith
		float t_hor = smoothstep(0.0, 0.11, y);
		float t_mid = smoothstep(0.09, 0.30, y);
		float t_top = smoothstep(0.26, 0.72, y);
		col = mix(horizon_gold_col, cyan_band_col, t_hor);
		col = mix(col, mid_sky_col, t_mid);
		col = mix(col, zenith_col, t_top);

		// Subtle warm golden sun aura high right
		float sd = max(dot(normalize(EYEDIR), normalize(sun_dir)), 0.0);
		col += vec3(1.0, 0.90, 0.68) * (pow(sd, 12.0) * 0.28 + pow(sd, 96.0) * 0.45);
	} else {
		col = mix(horizon_gold_col, ground_col, smoothstep(0.0, 0.25, -y));
	}
	COLOR = col;
}
"""
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = sky_shader
	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.02
	_env.tonemap_white = 1.28
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.62
	_env.glow_enabled = true
	_env.glow_intensity = 0.26
	_env.glow_bloom = 0.035
	_env.glow_hdr_threshold = 1.42
	_env.sdfgi_enabled = false
	_env.ssao_enabled = true
	_env.ssao_radius = 1.25
	_env.ssao_intensity = 1.20
	_env.fog_enabled = true
	_env.fog_light_color = Color.html("#8ECAF0")
	_env.fog_density = 0.00018
	_env.fog_aerial_perspective = 0.04

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	# Warm radiant golden-morning sunlight casting crisp painterly shadows
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-30.0, -34.0, 0.0)
	_sun.light_color = Color(1.0, 0.94, 0.80)
	_sun.light_energy = 2.45
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.025
	_sun.shadow_blur = 1.35
	add_child(_sun)

	# Luminous azure sky fill so shadow faces breathe with painterly Ghibli blues
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-34.0, 146.0, 0.0)
	fill.light_color = Color(0.56, 0.78, 1.0)
	fill.light_energy = 0.56
	fill.shadow_enabled = false
	add_child(fill)

	_cam = Camera3D.new()
	_cam.fov = 37.0
	_cam.current = true
	add_child(_cam)

	var sobel_shader := load("res://shaders/sobel_ink_post.gdshader") as Shader
	if sobel_shader != null:
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		q.flip_faces = true
		_sobel_mat = ShaderMaterial.new()
		_sobel_mat.shader = sobel_shader
		var qmi := MeshInstance3D.new()
		qmi.mesh = q
		qmi.material_override = _sobel_mat
		qmi.extra_cull_margin = 16384.0
		qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cam.add_child(qmi)

	var factory := ProceduralModelFactory.new()

	_build_sanctuary_island(factory)
	_build_mossy_granite_sando()

	# Shimmering Sunlit Cerulean Sanctuary Lake
	var water := MeshInstance3D.new()
	var wp := PlaneMesh.new()
	wp.size = Vector2(240.0, 240.0)
	wp.subdivide_width = 48
	wp.subdivide_depth = 48
	water.mesh = wp
	var wsh := load("res://shaders/hokusai_water_4k.gdshader") as Shader
	if wsh != null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = wsh
		_water_mat.set_shader_parameter("sky_reflect_color", Color.html("#5CA8E6"))
		water.material_override = _water_mat
	water.position = Vector3(0.0, -0.42, 0.0)
	add_child(water)

	_build_miyazaki_horizon()

	# Monumental Vermilion Torii Gate
	var torii_prefab := factory.find_prefab("prop_torii_gate")
	if torii_prefab != null:
		var tnode := torii_prefab.instantiate() as Node3D
		if tnode != null:
			tnode.position = Vector3(0.0, 0.28, -0.35)
			tnode.scale = Vector3.ONE * 1.28
			add_child(tnode)

	_build_animated_sanctuary_actors(factory)

	# Framing Blooming Sakura Trees, Bamboo Groves & Berry Bushes
	var sakura_prefab := factory.find_prefab("tree_sakura")
	if sakura_prefab != null:
		for ts in [
			[Vector3(-5.8, 0.22, -2.2), 1.08, 0.4],
			[Vector3(6.1, 0.22, -3.1), 0.98, -1.2],
			[Vector3(-4.8, 0.18, -6.2), 0.86, 2.1],
			[Vector3(5.4, 0.18, -6.8), 0.82, -2.4],
		]:
			var snode := sakura_prefab.instantiate() as Node3D
			if snode != null:
				snode.position = ts[0]
				snode.scale = Vector3.ONE * float(ts[1])
				snode.rotation.y = float(ts[2])
				add_child(snode)

	var bamboo_prefab := factory.find_prefab("tree_bamboo")
	if bamboo_prefab != null:
		for bs in [[Vector3(5.2, 0.22, -5.8), 0.95, 0.6], [Vector3(6.8, 0.18, -1.2), 0.88, 1.9]]:
			var bnode := bamboo_prefab.instantiate() as Node3D
			if bnode != null:
				bnode.position = bs[0]
				bnode.scale = Vector3.ONE * float(bs[1])
				bnode.rotation.y = float(bs[2])
				add_child(bnode)

	var bush_prefab := factory.find_prefab("res_berry_bush")
	if bush_prefab != null:
		for bp in [Vector3(-4.6, 0.24, 1.6), Vector3(4.8, 0.24, 1.3), Vector3(-6.2, 0.20, 3.6), Vector3(5.8, 0.20, 4.1)]:
			var bush := bush_prefab.instantiate() as Node3D
			if bush != null:
				bush.position = bp
				bush.scale = Vector3.ONE * 0.85
				add_child(bush)

	_build_menu_grass()

	# Flanking Stone Lanterns
	_lantern_lights.clear()
	var lantern_prefab := factory.find_prefab("prop_stone_lantern")
	var lantern_positions := [
		Vector3(-3.35, 0.28, 3.85),
		Vector3(3.35, 0.28, 3.85),
		Vector3(-3.85, 0.28, -3.75),
		Vector3(3.85, 0.28, -3.75),
		Vector3(-2.55, 0.16, 7.65),
		Vector3(2.55, 0.16, 7.65),
	]
	for i in range(lantern_positions.size()):
		var lp: Vector3 = lantern_positions[i]
		if lantern_prefab != null:
			var lnode := lantern_prefab.instantiate() as Node3D
			if lnode != null:
				lnode.position = lp
				lnode.scale = Vector3.ONE * (0.82 if i >= 4 else 1.0)
				add_child(lnode)
		if i < 4:
			var omni := OmniLight3D.new()
			omni.position = lp + Vector3(0.0, 1.55, 0.0)
			omni.light_color = Color(1.0, 0.82, 0.48)
			omni.light_energy = 1.65
			omni.omni_range = 9.0
			add_child(omni)
			_lantern_lights.append(omni)

	# Delicate Floating Sakura Petals in the sunlit morning breeze (clean poster composition!)
	_sakura = GPUParticles3D.new()
	_sakura.amount = 140
	_sakura.lifetime = 9.0
	_sakura.preprocess = 2.5
	_sakura.position = Vector3(0.0, 11.0, 0.0)
	_sakura.visibility_aabb = AABB(Vector3(-28, -14, -28), Vector3(56, 28, 56))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22.0, 3.5, 22.0)
	pm.direction = Vector3(0.75, -0.40, 0.22)
	pm.spread = 28.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.25, -0.78, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.angular_velocity_min = -140.0
	pm.angular_velocity_max = 140.0
	pm.scale_min = 0.65
	pm.scale_max = 1.18
	pm.color = Color(1.0, 0.82, 0.90)
	_sakura.process_material = pm
	var pq := QuadMesh.new()
	pq.size = Vector2(0.18, 0.20)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var psm := ShaderMaterial.new()
		psm.shader = petal_sh
		pq.material = psm
	_sakura.draw_pass_1 = pq
	add_child(_sakura)


func _build_sanctuary_island(factory: ProceduralModelFactory) -> void:
	var shore := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 10.6
	scyl.bottom_radius = 14.0
	scyl.height = 1.85
	scyl.radial_segments = 36
	shore.mesh = scyl
	shore.material_override = _make_procedural_rock_material(Color(0.32, 0.30, 0.29), Color(0.24, 0.44, 0.20), 77)
	shore.position = Vector3(0.0, -1.06, 0.0)
	add_child(shore)

	var island := MeshInstance3D.new()
	var icyl := CylinderMesh.new()
	icyl.top_radius = 9.9
	icyl.bottom_radius = 10.9
	icyl.height = 0.74
	icyl.radial_segments = 36
	island.mesh = icyl
	island.material_override = _make_procedural_moss_meadow_material()
	island.position = Vector3(0.0, -0.07, 0.0)
	add_child(island)

	var boulder_mat := _make_procedural_rock_material(Color(0.42, 0.41, 0.38), Color(0.28, 0.48, 0.20), 131)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for bi in range(14):
		var ang := float(bi) * (TAU / 14.0) + rng.randf_range(-0.14, 0.14)
		if absf(sin(ang)) < 0.34 and cos(ang) > 0.55:
			continue
		var rad := rng.randf_range(8.4, 9.7)
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.55, 1.10)
		sm.height = sm.radius * rng.randf_range(1.15, 1.55)
		sm.radial_segments = 10
		sm.rings = 6
		b.mesh = sm
		b.material_override = boulder_mat
		b.position = Vector3(sin(ang) * rad, rng.randf_range(-0.18, 0.16), cos(ang) * rad)
		b.scale = Vector3(rng.randf_range(0.85, 1.4), rng.randf_range(0.55, 0.85), rng.randf_range(0.85, 1.35))
		b.rotation.y = rng.randf() * TAU
		add_child(b)

	if factory == null:
		pass


func _build_mossy_granite_sando() -> void:
	var granite_light := _make_procedural_granite_material(Color(0.76, 0.73, 0.67), Color(0.28, 0.46, 0.21), 301)
	var granite_dark := _make_procedural_granite_material(Color(0.58, 0.56, 0.52), Color(0.24, 0.42, 0.18), 317)
	var curb_mat := _make_procedural_granite_material(Color(0.50, 0.49, 0.46), Color(0.28, 0.46, 0.20), 331)

	for si in range(7):
		var w := 2.95 - absf(float(si) - 3.0) * 0.08
		var zpos := 6.6 - float(si) * 1.62
		var xoff := sin(float(si) * 1.4) * 0.05
		var ry := sin(float(si) * 2.1) * 0.022

		var base_slab := MeshInstance3D.new()
		var bm_base := BoxMesh.new()
		bm_base.size = Vector3(w + 0.14, 0.11, 1.44)
		base_slab.mesh = bm_base
		base_slab.material_override = granite_dark
		base_slab.position = Vector3(xoff, 0.255, zpos)
		base_slab.rotation.y = ry
		add_child(base_slab)

		var top_slab := MeshInstance3D.new()
		var bm_top := BoxMesh.new()
		bm_top.size = Vector3(w - 0.02, 0.09, 1.30)
		top_slab.mesh = bm_top
		top_slab.material_override = granite_light if (si % 2 == 0) else granite_dark
		top_slab.position = Vector3(xoff, 0.315, zpos)
		top_slab.rotation.y = ry
		add_child(top_slab)

		for side in [-1.0, 1.0]:
			var curb := MeshInstance3D.new()
			var cbm := BoxMesh.new()
			cbm.size = Vector3(0.24, 0.22, 1.24)
			curb.mesh = cbm
			curb.material_override = curb_mat
			curb.position = Vector3(xoff + side * (w * 0.5 + 0.19), 0.31, zpos)
			curb.rotation.y = ry * 0.6
			add_child(curb)

	for step_i in range(4):
		var sw := 3.35 + float(step_i) * 0.36
		var sz := 8.15 + float(step_i) * 0.66
		var sy := 0.22 - float(step_i) * 0.17

		var step_base := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(sw + 0.12, 0.18, 0.72)
		step_base.mesh = sb
		step_base.material_override = granite_dark
		step_base.position = Vector3(0.0, sy, sz)
		add_child(step_base)

		var step_cap := MeshInstance3D.new()
		var sc := BoxMesh.new()
		sc.size = Vector3(sw - 0.04, 0.07, 0.62)
		step_cap.mesh = sc
		step_cap.material_override = granite_light
		step_cap.position = Vector3(0.0, sy + 0.105, sz)
		add_child(step_cap)

		for side in [-1.0, 1.0]:
			var wall := MeshInstance3D.new()
			var wb := BoxMesh.new()
			wb.size = Vector3(0.32, 0.36, 0.70)
			wall.mesh = wb
			wall.material_override = curb_mat
			wall.position = Vector3(side * (sw * 0.5 + 0.16), sy + 0.14, sz)
			add_child(wall)


func _build_miyazaki_horizon() -> void:
	var fuji_mat := StandardMaterial3D.new()
	fuji_mat.vertex_color_use_as_albedo = true
	fuji_mat.roughness = 0.94
	fuji_mat.metallic = 0.0
	fuji_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	# Iconic sunlit Mount Fuji framed cleanly right of center
	var fuji := MeshInstance3D.new()
	fuji.name = "MiyazakiMountFuji"
	fuji.mesh = _build_fuji_mesh(32.0, 3.2, 20.5, 48, 20)
	fuji.material_override = fuji_mat
	fuji.position = Vector3(11.0, -1.6, -78.0)
	fuji.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fuji)

	# Layered atmospheric Miyazaki cerulean-emerald mountain ridges
	var ridge_specs := [
		{
			"name": "FarRidgeRight", "pos": Vector3(44.0, -1.4, -74.0), "rot_y": -0.18,
			"w": 84.0, "d": 26.0, "h": 15.0, "seed": 11,
			"base_col": Color(0.42, 0.60, 0.74), "peak_col": Color(0.24, 0.42, 0.62),
		},
		{
			"name": "FarRidgeLeft", "pos": Vector3(-36.0, -1.4, -68.0), "rot_y": 0.22,
			"w": 76.0, "d": 24.0, "h": 14.5, "seed": 23,
			"base_col": Color(0.40, 0.58, 0.72), "peak_col": Color(0.22, 0.40, 0.60),
		},
		{
			"name": "MidFoothillRight", "pos": Vector3(26.0, -1.2, -52.0), "rot_y": -0.12,
			"w": 58.0, "d": 18.0, "h": 9.8, "seed": 37,
			"base_col": Color(0.28, 0.50, 0.42), "peak_col": Color(0.22, 0.46, 0.48),
		},
		{
			"name": "MidFoothillLeft", "pos": Vector3(-28.0, -1.2, -48.0), "rot_y": 0.16,
			"w": 54.0, "d": 16.0, "h": 9.0, "seed": 53,
			"base_col": Color(0.26, 0.48, 0.38), "peak_col": Color(0.20, 0.44, 0.46),
		},
	]
	for rs in ridge_specs:
		var rm := MeshInstance3D.new()
		rm.name = str(rs["name"])
		rm.mesh = _build_mountain_ridge_mesh(
			float(rs["w"]), float(rs["d"]), float(rs["h"]), int(rs["seed"]),
			rs["base_col"] as Color, rs["peak_col"] as Color
		)
		rm.material_override = fuji_mat
		rm.position = rs["pos"] as Vector3
		rm.rotation.y = float(rs["rot_y"])
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rm)

	# Radiant Golden Morning Sun Disc & Soft Halo (render_priority=2 to draw cleanly after Sobel!)
	var sun_disc := MeshInstance3D.new()
	sun_disc.name = "MorningSunDisc"
	var sun_quad := QuadMesh.new()
	sun_quad.size = Vector2(24.0, 24.0)
	sun_disc.mesh = sun_quad
	var sun_mat := StandardMaterial3D.new()
	sun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sun_mat.albedo_texture = _make_morning_sun_texture()
	sun_mat.albedo_color = Color(1.22, 1.12, 0.96, 1.0)
	sun_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sun_mat.disable_fog = true
	sun_mat.render_priority = 2
	sun_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sun_disc.material_override = sun_mat
	sun_disc.position = Vector3(24.0, 18.5, -76.0)
	sun_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sun_disc)

	# Towering Sunlit Miyazaki Cumulus Cloud Banks drifting lazily across the azure sky
	_cloud_ribbons.clear()
	var cloud_tex := _make_miyazaki_cloud_texture()
	var cloud_specs := [
		{ "pos": Vector3(-16.0, 9.2, -54.0),  "sz": Vector2(30.0, 9.2),  "col": Color(1.0, 0.99, 0.95, 0.94), "spd": 0.055, "span": 3.0, "ph": 0.0 },
		{ "pos": Vector3(22.0, 10.4, -58.0),  "sz": Vector2(34.0, 10.5), "col": Color(1.0, 0.98, 0.94, 0.92), "spd": 0.048, "span": 3.4, "ph": 1.6 },
		{ "pos": Vector3(2.5, 6.8, -46.0),    "sz": Vector2(24.0, 7.2),  "col": Color(1.0, 0.98, 0.92, 0.86), "spd": 0.072, "span": 2.2, "ph": 3.1 },
		{ "pos": Vector3(32.0, 6.2, -44.0),   "sz": Vector2(24.0, 7.2),  "col": Color(1.0, 0.97, 0.90, 0.84), "spd": 0.064, "span": 2.5, "ph": 4.7 },
		{ "pos": Vector3(-28.0, 6.4, -44.0),  "sz": Vector2(24.0, 7.2),  "col": Color(1.0, 0.98, 0.92, 0.86), "spd": 0.066, "span": 2.0, "ph": 2.2 },
	]
	for cs in cloud_specs:
		var cm := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = cs["sz"] as Vector2
		cm.mesh = qm
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cmat.disable_fog = true
		cmat.render_priority = 3
		cmat.albedo_texture = cloud_tex
		cmat.albedo_color = cs["col"] as Color
		cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		cm.material_override = cmat
		var p: Vector3 = cs["pos"] as Vector3
		cm.position = p
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cm)
		_cloud_ribbons.append({
			"node": cm, "base_x": p.x, "base_y": p.y,
			"speed": cs["spd"], "span": cs["span"], "phase": cs["ph"]
		})


func _build_fuji_mesh(base_r: float, top_r: float, height: float, radial_segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid_v: Array = []
	var grid_c: Array = []

	for ri in range(rings + 1):
		var t := float(ri) / float(rings)
		var y := t * height
		var r_base := lerpf(top_r, base_r, pow(1.0 - t, 1.72))
		var ring_v: Array[Vector3] = []
		var ring_c: Array[Color] = []

		for si in range(radial_segs + 1):
			var ang := float(si) / float(radial_segs) * TAU
			var gully := sin(ang * 7.0 + 0.4) * 0.55 + sin(ang * 13.0 + 1.9) * 0.30 + cos(ang * 19.0 - 0.5) * 0.15
			var r_mod := 1.0 + gully * 0.055 * (1.0 - t * 0.55)
			var r := r_base * r_mod
			var rim_y := y
			if ri == rings:
				rim_y += sin(ang * 5.0) * 0.28 + cos(ang * 9.0) * 0.16

			ring_v.append(Vector3(cos(ang) * r, rim_y, sin(ang) * r))

			var snow_line := 0.63 + 0.075 * sin(ang * 7.0 + 0.4) + 0.045 * cos(ang * 13.0 + 1.1)
			var snow_t := smoothstep(snow_line - 0.045, snow_line + 0.055, t)
			var base_mist := Color(0.56, 0.70, 0.80).lerp(Color(0.24, 0.42, 0.64), smoothstep(0.0, 0.52, t))
			var slope_col := base_mist.lerp(Color(0.26, 0.44, 0.66), smoothstep(0.45, 0.72, t))
			var sun_face := clampf(cos(ang - 0.35) * 0.5 + 0.5, 0.0, 1.0)
			var snow_col := Color(0.92, 0.95, 0.99).lerp(Color(1.0, 0.98, 0.92), sun_face * 0.85)
			ring_c.append(slope_col.lerp(snow_col, snow_t))

		grid_v.append(ring_v)
		grid_c.append(ring_c)

	for ri in range(rings):
		for si in range(radial_segs):
			var v00: Vector3 = grid_v[ri][si]
			var v10: Vector3 = grid_v[ri][si + 1]
			var v01: Vector3 = grid_v[ri + 1][si]
			var v11: Vector3 = grid_v[ri + 1][si + 1]
			var c00: Color = grid_c[ri][si]
			var c10: Color = grid_c[ri][si + 1]
			var c01: Color = grid_c[ri + 1][si]
			var c11: Color = grid_c[ri + 1][si + 1]

			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c01); st.add_vertex(v01)
			st.set_color(c11); st.add_vertex(v11)
			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c11); st.add_vertex(v11)
			st.set_color(c10); st.add_vertex(v10)

	var crater_c := Vector3(0.0, height - 0.55, 0.0)
	var crater_col := Color(0.98, 0.96, 0.92)
	for si in range(radial_segs):
		st.set_color(grid_c[rings][si]); st.add_vertex(grid_v[rings][si])
		st.set_color(crater_col); st.add_vertex(crater_c)
		st.set_color(grid_c[rings][si + 1]); st.add_vertex(grid_v[rings][si + 1])

	st.generate_normals()
	return st.commit()


func _build_mountain_ridge_mesh(
	width: float,
	depth: float,
	max_height: float,
	seed_val: int,
	base_col: Color,
	peak_col: Color
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 28
	var nz := 8
	var pts: Array = []
	var cols: Array = []
	var p1 := float(seed_val) * 0.73
	var p2 := float(seed_val) * 1.41

	for iz in range(nz + 1):
		var vz := float(iz) / float(nz)
		var z := (vz - 0.5) * depth
		var ridge_env := pow(maxf(0.0, sin(vz * PI)), 1.15)
		var row_p: Array[Vector3] = []
		var row_c: Array[Color] = []

		for ix in range(nx + 1):
			var vx := float(ix) / float(nx)
			var x := (vx - 0.5) * width
			var end_fade := pow(maxf(0.0, sin(vx * PI)), 0.85)
			var h_wave := (
				0.50
				+ 0.34 * sin(vx * TAU * 1.5 + p1)
				+ 0.22 * absf(sin(vx * TAU * 3.2 + p2))
				+ 0.14 * cos(vx * TAU * 6.5 - p1 * 0.6)
				+ 0.08 * sin(vx * TAU * 11.0 + vz * 4.2 + p2)
			)
			var y := maxf(0.0, max_height * end_fade * ridge_env * clampf(h_wave, 0.15, 1.15))
			row_p.append(Vector3(x, y, z))

			var ht := clampf(y / maxf(1.0, max_height), 0.0, 1.0)
			var mist_tint := base_col.lerp(peak_col, smoothstep(0.08, 0.85, ht))
			var crest_rim := Color(0.95, 0.92, 0.78)
			row_c.append(mist_tint.lerp(crest_rim, smoothstep(0.80, 1.0, ht) * 0.22))

		pts.append(row_p)
		cols.append(row_c)

	for iz in range(nz):
		for ix in range(nx):
			var v00: Vector3 = pts[iz][ix]
			var v10: Vector3 = pts[iz][ix + 1]
			var v01: Vector3 = pts[iz + 1][ix]
			var v11: Vector3 = pts[iz + 1][ix + 1]
			var c00: Color = cols[iz][ix]
			var c10: Color = cols[iz][ix + 1]
			var c01: Color = cols[iz + 1][ix]
			var c11: Color = cols[iz + 1][ix + 1]

			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c10); st.add_vertex(v10)
			st.set_color(c11); st.add_vertex(v11)
			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c11); st.add_vertex(v11)
			st.set_color(c01); st.add_vertex(v01)

	st.generate_normals()
	return st.commit()


# =============================================================================
# 2. Live Animated Game Models in the 3D Shrine Sanctuary
# =============================================================================

func _build_animated_sanctuary_actors(factory: ProceduralModelFactory) -> void:
	var shiro_prefab := factory.find_prefab("unit_hero_shiro")
	if shiro_prefab != null:
		var snode := shiro_prefab.instantiate() as Node3D
		if snode != null:
			snode.name = "ShowcaseDragonShiro"
			snode.scale = Vector3.ONE * 1.18
			snode.position = _eval_dragon_path(0.85)
			add_child(snode)
			_setup_animated_showcase_actor(snode, "Fly", 0.92)
			_dragon_shiro = snode

	_samurai_clan_mats.clear()
	var sam_prefab := factory.find_prefab("unit_samurai")
	if sam_prefab != null:
		var gnode := sam_prefab.instantiate() as Node3D
		if gnode != null:
			gnode.name = "ShowcaseSamuraiGuard"
			gnode.position = Vector3(-2.35, 0.29, 2.05)
			gnode.rotation.y = 0.44
			gnode.scale = Vector3.ONE * 1.10
			add_child(gnode)
			_setup_animated_showcase_actor(gnode, "Idle", 1.0)
			_collect_clan_materials(gnode)
			_samurai_guard = gnode

	var pole := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 0.028
	pcyl.bottom_radius = 0.038
	pcyl.height = 3.05
	pole.mesh = pcyl
	pole.material_override = factory.make_comic_material(Color(0.18, 0.12, 0.09), false, Color.WHITE, false, 0.72, 0.08)
	pole.position = Vector3(-3.45, 1.80, 1.42)
	add_child(pole)

	var crossbar := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.56, 0.04, 0.04)
	crossbar.mesh = cbox
	crossbar.material_override = pole.material_override
	crossbar.position = Vector3(-3.17, 3.22, 1.42)
	add_child(crossbar)

	_banner_cloth = MeshInstance3D.new()
	var bquad := BoxMesh.new()
	bquad.size = Vector3(0.48, 1.62, 0.025)
	_banner_cloth.mesh = bquad
	_banner_mat = StandardMaterial3D.new()
	_banner_mat.albedo_color = Color.html("#c93126")
	_banner_mat.roughness = 0.76
	_banner_cloth.material_override = _banner_mat
	_banner_cloth.position = Vector3(-3.17, 2.38, 1.42)
	add_child(_banner_cloth)

	var wolf_prefab := factory.find_prefab("animal_amaterasu_wolf")
	if wolf_prefab != null:
		var wnode := wolf_prefab.instantiate() as Node3D
		if wnode != null:
			wnode.name = "ShowcaseAmaterasuWolf"
			wnode.position = Vector3(1.98, 0.29, 2.75)
			wnode.rotation.y = -0.38
			wnode.scale = Vector3.ONE * 1.05
			add_child(wnode)
			_setup_animated_showcase_actor(wnode, "Idle", 0.96)
			_upgrade_amaterasu_solar_flames(wnode)
			_wolf_guard = wnode

			var wolf_glow := OmniLight3D.new()
			wolf_glow.position = wnode.position + Vector3(0.0, 1.15, 0.2)
			wolf_glow.light_color = Color(1.0, 0.80, 0.42)
			wolf_glow.light_energy = 0.95
			wolf_glow.omni_range = 4.4
			add_child(wolf_glow)


func _setup_animated_showcase_actor(root: Node3D, preferred_clip: String, speed_scale: float = 1.0) -> void:
	var ap: AnimationPlayer = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is AnimationTree:
			(cur as AnimationTree).active = false
		elif cur is AnimationPlayer and ap == null:
			ap = cur as AnimationPlayer
		elif cur is SpringBoneSimulator3D:
			(cur as SpringBoneSimulator3D).active = true
		elif cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.visibility_range_begin = 0.0
			mi.visibility_range_end = 0.0
		for ch in cur.get_children():
			stack.append(ch)

	if ap == null:
		return

	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		if anim != null:
			var short_nm := String(aname).get_slice("/", String(aname).get_slice_count("/") - 1)
			if short_nm in ["Fly", "Idle", "Walk", "Run"]:
				anim.loop_mode = Animation.LOOP_LINEAR

	var chosen := preferred_clip if ap.has_animation(preferred_clip) else ("Idle" if ap.has_animation("Idle") else "")
	if chosen.is_empty():
		var list := ap.get_animation_list()
		if not list.is_empty():
			chosen = str(list[0])
	if not chosen.is_empty():
		ap.speed_scale = speed_scale
		ap.play(chosen)


func _collect_clan_materials(root: Node3D) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var scount := mi.mesh.get_surface_count() if mi.mesh != null else mi.get_surface_override_material_count()
			for s in range(scount):
				var mat := mi.get_active_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					if bool(smat.get_shader_parameter("use_player_color")):
						var dup := smat.duplicate() as ShaderMaterial
						mi.set_surface_override_material(s, dup)
						_samurai_clan_mats.append(dup)
		for ch in cur.get_children():
			stack.append(ch)


func _upgrade_amaterasu_solar_flames(root: Node3D) -> void:
	var fire_sh := load("res://shaders/spirit_fire.gdshader") as Shader
	if fire_sh == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and "solarflames" in cur.name.to_lower():
			var sf := ShaderMaterial.new()
			sf.shader = fire_sh
			sf.set_shader_parameter("core_color", Color(1.0, 0.98, 0.85))
			sf.set_shader_parameter("mid_color", Color(1.0, 0.68, 0.16))
			sf.set_shader_parameter("outer_color", Color(0.95, 0.22, 0.05))
			sf.set_shader_parameter("emission_strength", 2.9)
			sf.set_shader_parameter("flame_speed", 3.6)
			sf.set_shader_parameter("wobble_amp", 0.028)
			(cur as MeshInstance3D).material_override = sf
		for ch in cur.get_children():
			stack.append(ch)


# =============================================================================
# 3. Procedural PBR Surface & Sunlit Miyazaki Sky Textures
# =============================================================================

func _make_procedural_granite_material(stone_col: Color, moss_col: Color, seed_val: int) -> StandardMaterial3D:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	for y in range(sz):
		var vy := float(y) / float(sz)
		var edge_y := minf(vy, 1.0 - vy)
		for x in range(sz):
			var vx := float(x) / float(sz)
			var edge_x := minf(vx, 1.0 - vx)
			var edge_dist := minf(edge_x, edge_y)
			var speck := rng.randf_range(-0.075, 0.075)
			var vein := sin(vx * TAU * 3.0 + sin(vy * TAU * 2.0) * 1.4) * 0.028
			var chisel := sin(vy * TAU * 18.0 + vx * 2.0) * 0.014
			var c := Color(
				clampf(stone_col.r + speck + vein + chisel, 0.0, 1.0),
				clampf(stone_col.g + speck + vein + chisel, 0.0, 1.0),
				clampf(stone_col.b + speck * 0.92 + vein, 0.0, 1.0),
				1.0
			)
			var moss_noise := 0.5 + 0.5 * sin(vx * TAU * 5.0 + float(seed_val)) * cos(vy * TAU * 5.0 - float(seed_val) * 0.5)
			var moss_f := clampf((0.15 - edge_dist) * 6.5 * moss_noise, 0.0, 0.72)
			c = c.lerp(moss_col, moss_f)
			img.set_pixel(x, y, c)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.88
	mat.metallic = 0.02
	mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
	return mat


func _make_procedural_rock_material(rock_col: Color, moss_col: Color, seed_val: int) -> StandardMaterial3D:
	return _make_procedural_granite_material(rock_col, moss_col, seed_val)


func _make_procedural_moss_meadow_material() -> StandardMaterial3D:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421
	var grass_a := Color(0.32, 0.52, 0.22)
	var grass_b := Color(0.46, 0.64, 0.28)
	var soil := Color(0.32, 0.28, 0.18)
	for y in range(sz):
		var vy := float(y) / float(sz)
		for x in range(sz):
			var vx := float(x) / float(sz)
			var patch := 0.5 + 0.5 * sin(vx * TAU * 3.0 + cos(vy * TAU * 2.0)) * cos(vy * TAU * 3.0 - vx * TAU)
			var c := grass_a.lerp(grass_b, patch)
			var sp := rng.randf_range(-0.035, 0.035)
			c = c.lerp(soil, clampf(0.15 - patch * 0.15, 0.0, 0.18))
			img.set_pixel(x, y, Color(clampf(c.r + sp, 0, 1), clampf(c.g + sp, 0, 1), clampf(c.b + sp * 0.7, 0, 1), 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.90
	mat.uv1_scale = Vector3(4.0, 4.0, 4.0)
	return mat


func _make_morning_sun_texture() -> ImageTexture:
	var sz := 192
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var disc := 1.0 - smoothstep(0.30, 0.36, r)
			var corona := exp(-r * r * 4.2) * 0.68
			var alpha := clampf(maxf(disc, corona) * (1.0 - smoothstep(0.84, 1.0, r)), 0.0, 1.0)
			var col := Color(1.0, 0.92, 0.66).lerp(Color(1.0, 0.99, 0.92), disc)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	return ImageTexture.create_from_image(img)


func _make_miyazaki_cloud_texture() -> ImageTexture:
	# Painterly billowing Studio-Ghibli sunlit white cumulus cloud cluster with cool azure underside
	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var puffs := [
		[0.24, 0.62, 0.17, 0.25],
		[0.37, 0.44, 0.20, 0.34],
		[0.52, 0.34, 0.22, 0.38],
		[0.67, 0.46, 0.19, 0.32],
		[0.79, 0.62, 0.15, 0.23],
		[0.48, 0.64, 0.34, 0.22],
	]
	for y in range(h):
		var v := (float(y) + 0.5) / float(h)
		for x in range(w):
			var u := (float(x) + 0.5) / float(w)
			var cov := 0.0
			for pf in puffs:
				var dx := (u - float(pf[0])) / float(pf[2])
				var dy := (v - float(pf[1])) / float(pf[3])
				var d := sqrt(dx * dx + dy * dy)
				cov = maxf(cov, 1.0 - smoothstep(0.70, 1.02, d))
			# Soft flat Ghibli cloud base
			var base_cut := 1.0 - smoothstep(0.72, 0.84, v)
			var alpha := clampf(cov * base_cut, 0.0, 1.0)
			# Sunlit warm cream top -> cool lavender-cerulean cloud belly
			var shade := smoothstep(0.28, 0.78, v)
			var top_c := Color(1.0, 0.99, 0.94)
			var mid_c := Color(0.97, 0.94, 0.89)
			var bot_c := Color(0.68, 0.77, 0.89)
			var col := top_c.lerp(mid_c, clampf(shade * 1.4, 0.0, 1.0)).lerp(bot_c, smoothstep(0.45, 0.88, shade))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	return ImageTexture.create_from_image(img)


func _build_menu_grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := [
		[Vector3(-0.08, 0.0, -0.05), 0.42, 0.036, 0.2, 0.08],
		[Vector3( 0.09, 0.0, -0.04), 0.36, 0.032, 1.4, 0.07],
		[Vector3(-0.02, 0.0,  0.09), 0.48, 0.038, 2.7, 0.10],
		[Vector3( 0.05, 0.0,  0.07), 0.31, 0.030, 4.1, 0.06],
		[Vector3(-0.09, 0.0,  0.04), 0.39, 0.034, 5.2, 0.08],
	]
	for b in blades:
		var base: Vector3 = b[0]
		var h: float = float(b[1])
		var w: float = float(b[2])
		var ang: float = float(b[3])
		var bend: float = float(b[4])
		var rx := Vector3(cos(ang), 0.0, sin(ang))
		var fwd := Vector3(-sin(ang), 0.0, cos(ang))
		var p0 := base - rx * w
		var p1 := base + rx * w
		var pm0 := base - rx * (w * 0.55) + Vector3(0, h * 0.55, 0) + fwd * (bend * 0.35)
		var pm1 := base + rx * (w * 0.55) + Vector3(0, h * 0.55, 0) + fwd * (bend * 0.35)
		var pt := base + Vector3(0, h, 0) + fwd * bend
		st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
		st.set_uv(Vector2(1, 0.45)); st.add_vertex(pm1)
		st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 0.45)); st.add_vertex(pm1)
		st.set_uv(Vector2(0, 0.45)); st.add_vertex(pm0)
		st.set_uv(Vector2(0, 0.45)); st.add_vertex(pm0)
		st.set_uv(Vector2(1, 0.45)); st.add_vertex(pm1)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(pt)
	st.generate_normals()
	var gmesh := st.commit()
	var gsh := load("res://shaders/meadow_grass.gdshader") as Shader
	if gsh != null:
		var gm := ShaderMaterial.new()
		gm.shader = gsh
		gmesh.surface_set_material(0, gm)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = gmesh
	mm.instance_count = 440
	var rng := RandomNumberGenerator.new()
	rng.seed = 4077
	var idx := 0
	for _attempt in range(960):
		if idx >= 440:
			break
		var r := sqrt(rng.randf()) * 8.8
		var a := rng.randf() * TAU
		var gx := cos(a) * r
		var gz := sin(a) * r
		if absf(gx) < 2.05 and gz > -4.6 and gz < 8.6:
			continue
		var sc := rng.randf_range(0.75, 1.38)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		mm.set_instance_transform(idx, Transform3D(b, Vector3(gx, 0.28, gz)))
		idx += 1
	mm.visible_instance_count = idx

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "MenuGrassTufts"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# =============================================================================
# 4. Dedicated-Page Editorial UI (HOME / SKIRMISH / TRAINING / MP / SETTINGS)
# =============================================================================

func _build_menu_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 5
	add_child(_ui_layer)

	_ui_root = Control.new()
	_ui_root.name = "MainMenuRoot"
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.theme = JapaneseUiTheme.create_master_theme()
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_ui_root)

	_build_home_page()
	_build_skirmish_page()
	_build_training_page()

	# Dedicated Settings Page (with Diagnostics: Model Gallery & Stress Test)
	_settings_modal = SettingsModal.new(false)
	_settings_modal.closed.connect(func() -> void:
		if _active_page == MenuPage.SETTINGS:
			_switch_page(MenuPage.HOME)
	)
	_ui_layer.add_child(_settings_modal)


func _build_home_page() -> void:
	_home_page = Control.new()
	_home_page.name = "PageHome"
	_home_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_home_page)

	# Seamless soft vertical sumi-ink atmospheric wash on left 40% (NO boxy border!)
	var grad := Gradient.new()
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(0.045, 0.038, 0.058, 0.78))
	grad.add_point(0.46, Color(0.045, 0.038, 0.058, 0.44))
	grad.add_point(0.78, Color(0.045, 0.038, 0.058, 0.10))
	grad.set_offset(grad.get_point_count() - 1, 1.0)
	grad.set_color(grad.get_point_count() - 1, Color(0.045, 0.038, 0.058, 0.0))

	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 512
	gtex.height = 16
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)

	var left_wash := TextureRect.new()
	left_wash.texture = gtex
	left_wash.anchor_left = 0.0
	left_wash.anchor_right = 0.42
	left_wash.anchor_top = 0.0
	left_wash.anchor_bottom = 1.0
	left_wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_wash.stretch_mode = TextureRect.STRETCH_SCALE
	left_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_page.add_child(left_wash)

	# Floating Left Editorial Masthead + 5-Item Navigation Stack
	var col := VBoxContainer.new()
	col.anchor_left = 0.0
	col.anchor_right = 0.0
	col.anchor_top = 0.0
	col.anchor_bottom = 1.0
	col.offset_left = 68.0
	col.offset_right = 470.0
	col.offset_top = 56.0
	col.offset_bottom = -52.0
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_page.add_child(col)

	# Calligraphy Kanji Crest + Vermilion Hanko Seal
	var kanji_row := HBoxContainer.new()
	kanji_row.add_theme_constant_override("separation", 16)
	kanji_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(kanji_row)

	var kanji_lbl := Label.new()
	kanji_lbl.text = "神の国"
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		kanji_lbl.add_theme_font_override("font", kf)
	kanji_lbl.add_theme_font_size_override("font_size", 62)
	kanji_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	kanji_lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.04, 0.88))
	kanji_lbl.add_theme_constant_override("shadow_offset_x", 3)
	kanji_lbl.add_theme_constant_override("shadow_offset_y", 3)
	kanji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kanji_row.add_child(kanji_lbl)

	var stamp := JapaneseUiTheme.make_hanko_stamp(Vector2(54.0, 54.0), -6.0)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kanji_row.add_child(stamp)

	var title_lbl := Label.new()
	title_lbl.text = "KAMI NO KUNI"
	JapaneseUiTheme.style_display_label(title_lbl, 30, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title_lbl)

	var div := JapaneseUiTheme.make_brush_divider(9.0, Color(1.0, 0.90, 0.56, 0.92))
	div.custom_minimum_size = Vector2(310.0, 9.0)
	div.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(div)

	var sub_lbl := Label.new()
	sub_lbl.text = "Сказание эпохи Сэнгоку"
	JapaneseUiTheme.style_display_label(sub_lbl, 18, Color(1.0, 0.97, 0.90, 0.98), true)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub_lbl)

	var top_sp := Control.new()
	top_sp.custom_minimum_size = Vector2(0.0, 44.0)
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top_sp)

	# STRICT 5-ITEM VERTICAL NAVIGATION STACK (zero parentheses, zero debug modes!)
	var nav_stack := VBoxContainer.new()
	nav_stack.add_theme_constant_override("separation", 8)
	nav_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nav_stack)

	var nav_items := [
		{ "label": "Новая битва",   "action": func() -> void: _switch_page(MenuPage.SKIRMISH) },
		{ "label": "Сетевая игра",  "action": func() -> void: _switch_page(MenuPage.MULTIPLAYER) },
		{ "label": "Тренировка",    "action": func() -> void: _switch_page(MenuPage.TRAINING) },
		{ "label": "Настройки",     "action": func() -> void: _switch_page(MenuPage.SETTINGS) },
		{ "label": "Выход",         "action": func() -> void: get_tree().quit() },
	]
	for item in nav_items:
		nav_stack.add_child(_make_brush_nav_button(str(item["label"]), item["action"] as Callable))

	var bot_sp := Control.new()
	bot_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bot_sp)


func _make_brush_nav_button(label_txt: String, handler: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(360.0, 56.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var empty_sb := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)

	# Sweeping vermilion-gold brush wash revealed smoothly on hover
	var brush := TextureRect.new()
	brush.texture = JapaneseUiTheme.load_ui_tex("brush_hover_stroke.png")
	brush.set_anchors_preset(Control.PRESET_FULL_RECT)
	brush.offset_left = -16.0
	brush.offset_right = 18.0
	brush.offset_top = 2.0
	brush.offset_bottom = -2.0
	brush.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brush.stretch_mode = TextureRect.STRETCH_SCALE
	brush.modulate = Color(1.0, 1.0, 1.0, 0.0)
	brush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(brush)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 10.0
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_display_label(lbl, 24, Color(0.99, 0.96, 0.89), true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(lbl)

	btn.mouse_entered.connect(func() -> void:
		if not is_instance_valid(btn) or not btn.is_inside_tree():
			return
		var tw := btn.create_tween()
		tw.set_parallel(true)
		tw.tween_property(brush, "modulate:a", 0.94, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl, "offset_left", 22.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.94))
		var sm := get_node_or_null("/root/SoundManager")
		if sm != null and sm.has_method("play"):
			sm.play("ui_click", -15.5, 0.09, 75)
	)

	btn.mouse_exited.connect(func() -> void:
		if not is_instance_valid(btn) or not btn.is_inside_tree():
			return
		var tw := btn.create_tween()
		tw.set_parallel(true)
		tw.tween_property(brush, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl, "offset_left", 10.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.89))
	)

	btn.pressed.connect(func() -> void:
		_play_click()
		handler.call()
	)
	return btn


# =============================================================================
# 5. Dedicated Sunlit Cream Washi Scroll Setup Pages (SKIRMISH & TRAINING)
# =============================================================================

func _build_washi_setup_shell(page_name: String, title_ru: String, kanji_mark: String) -> Dictionary:
	var page := Control.new()
	page.name = page_name
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.visible = false
	_ui_root.add_child(page)

	# Dock the Washi emakimono scroll gracefully on the right so the live 3D Clan Samurai shines on the left!
	var align_box := HBoxContainer.new()
	align_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	align_box.offset_left = 48.0
	align_box.offset_right = -48.0
	align_box.offset_top = 42.0
	align_box.offset_bottom = -42.0
	align_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(align_box)

	var left_stage_sp := Control.new()
	left_stage_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_stage_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	align_box.add_child(left_stage_sp)

	# Horizontal scroll assembly: [Left Cedar Jiku Roller] [Cream Washi Parchment] [Right Cedar Jiku Roller]
	var scroll_wrap := HBoxContainer.new()
	scroll_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scroll_wrap.add_theme_constant_override("separation", -4)
	align_box.add_child(scroll_wrap)

	scroll_wrap.add_child(JapaneseUiTheme.make_jiku_roller(24.0))

	var parchment := PanelContainer.new()
	parchment.custom_minimum_size = Vector2(676.0, 0.0)
	parchment.mouse_filter = Control.MOUSE_FILTER_STOP
	parchment.add_theme_stylebox_override("panel", JapaneseUiTheme.make_washi_scroll(32, 24, Color.WHITE))
	scroll_wrap.add_child(parchment)

	scroll_wrap.add_child(JapaneseUiTheme.make_jiku_roller(24.0))

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	parchment.add_child(body)

	# Scroll Header: [← Назад]  |  Title + Kanji  |  [Hanko Seal]
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	body.add_child(hdr)

	var back_btn := Button.new()
	back_btn.text = "← Назад"
	back_btn.custom_minimum_size = Vector2(116.0, 40.0)
	back_btn.add_theme_font_size_override("font_size", 15)
	JapaneseUiTheme.apply_washi_button(back_btn, false, JapaneseUiTheme.COL_VERMILION, 12, 6)
	back_btn.pressed.connect(func() -> void:
		_play_click()
		_switch_page(MenuPage.HOME)
	)
	hdr.add_child(back_btn)

	var title_h := HBoxContainer.new()
	title_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_h.alignment = BoxContainer.ALIGNMENT_CENTER
	title_h.add_theme_constant_override("separation", 10)
	hdr.add_child(title_h)

	var k_lbl := Label.new()
	k_lbl.text = kanji_mark
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		k_lbl.add_theme_font_override("font", kf)
	k_lbl.add_theme_font_size_override("font_size", 24)
	k_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_CRIMSON_INK)
	title_h.add_child(k_lbl)

	var t_lbl := Label.new()
	t_lbl.text = title_ru
	JapaneseUiTheme.style_display_label(t_lbl, 28, JapaneseUiTheme.COL_SUMI_INK, false)
	title_h.add_child(t_lbl)

	hdr.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(44.0, 44.0), 5.0))

	body.add_child(JapaneseUiTheme.make_brush_divider(9.0, Color(0.66, 0.36, 0.14, 0.85)))

	return { "page": page, "body": body }


func _populate_clan_picker(parent: VBoxContainer, btn_dict: Dictionary) -> Dictionary:
	var sec_lbl := Label.new()
	sec_lbl.text = "Выбор клана"
	JapaneseUiTheme.style_display_label(sec_lbl, 18, JapaneseUiTheme.COL_SUMI_INK, false)
	parent.add_child(sec_lbl)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	parent.add_child(grid)

	for cd in CLAN_DEFS:
		var ckey: String = str(cd["key"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(114.0, 126.0)
		JapaneseUiTheme.apply_washi_button(btn, false, Color.html(str(cd["color"])), 6, 8)

		var bv := VBoxContainer.new()
		bv.set_anchors_preset(Control.PRESET_FULL_RECT)
		bv.offset_left = 6
		bv.offset_right = -6
		bv.offset_top = 8
		bv.offset_bottom = -6
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", 5)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bv)

		var pbox := JapaneseUiTheme.make_woodblock_portrait(
			GameSettings.load_icon(str(cd["icon"])),
			66.0, 56.0, Color.html(str(cd["color"])), true, false
		)
		bv.add_child(pbox["frame"])

		var n_lbl := Label.new()
		n_lbl.text = str(cd["short"])
		n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		JapaneseUiTheme.style_sumi_label(n_lbl, 14, JapaneseUiTheme.COL_SUMI_INK, true)
		n_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(n_lbl)

		var k_lbl := Label.new()
		k_lbl.text = str(cd["kanji"])
		k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var kf := JapaneseUiTheme.get_kanji_font()
		if kf != null:
			k_lbl.add_theme_font_override("font", kf)
		k_lbl.add_theme_font_size_override("font_size", 12)
		k_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_SUB)
		k_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(k_lbl)

		btn.pressed.connect(func() -> void:
			_selected_civ = ckey
			_play_click()
			_refresh_clan_visuals()
		)
		grid.add_child(btn)
		btn_dict[ckey] = btn

	# Clan Detail Parchment Plaque (dark sumi ink on sunlit cream — maximum readability!)
	var plaque := PanelContainer.new()
	var pst := StyleBoxFlat.new()
	pst.bg_color = Color(0.988, 0.964, 0.910, 0.96)
	pst.border_color = Color(0.62, 0.48, 0.28, 0.72)
	pst.set_border_width_all(1)
	pst.set_corner_radius_all(8)
	pst.content_margin_left = 14
	pst.content_margin_right = 14
	pst.content_margin_top = 12
	pst.content_margin_bottom = 12
	plaque.add_theme_stylebox_override("panel", pst)
	parent.add_child(plaque)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 14)
	plaque.add_child(ph)

	var u_frame := JapaneseUiTheme.make_woodblock_portrait(null, 82.0, 72.0, JapaneseUiTheme.COL_VERMILION, false, false)
	ph.add_child(u_frame["frame"])

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.add_theme_constant_override("separation", 4)
	ph.add_child(tv)

	var c_title := Label.new()
	JapaneseUiTheme.style_display_label(c_title, 18, JapaneseUiTheme.COL_CRIMSON_INK, false)
	tv.add_child(c_title)

	var c_uniq := Label.new()
	c_uniq.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(c_uniq, 14, JapaneseUiTheme.COL_SUMI_INK, true)
	tv.add_child(c_uniq)

	var c_bon := Label.new()
	c_bon.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(c_bon, 14, JapaneseUiTheme.COL_SUMI_SUB, false)
	tv.add_child(c_bon)

	return {
		"unit_icon": u_frame["icon"],
		"title": c_title,
		"unique": c_uniq,
		"bonuses": c_bon,
	}


func _build_skirmish_page() -> void:
	var sh := _build_washi_setup_shell("PageSkirmish", "Новая битва", "出陣")
	_skirmish_page = sh["page"] as Control
	var body := sh["body"] as VBoxContainer

	var refs := _populate_clan_picker(body, _skirmish_clan_btns)
	_skirmish_unit_icon = refs["unit_icon"] as TextureRect
	_skirmish_clan_title = refs["title"] as Label
	_skirmish_clan_unique = refs["unique"] as Label
	_skirmish_clan_bonuses = refs["bonuses"] as Label

	body.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.66, 0.36, 0.14, 0.65)))

	# Match Settings Grid (zero parentheses, proper Russian grammar!)
	var cfg := GridContainer.new()
	cfg.columns = 2
	cfg.add_theme_constant_override("h_separation", 16)
	cfg.add_theme_constant_override("v_separation", 10)
	body.add_child(cfg)

	cfg.add_child(_make_washi_field_label("Сложность ИИ"))
	_diff_opt = OptionButton.new()
	_diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diff_opt.custom_minimum_size = Vector2(0.0, 40.0)
	_diff_opt.add_item("Лёгкая", 0)
	_diff_opt.add_item("Обычная", 1)
	_diff_opt.add_item("Сложная", 2)
	_diff_opt.select(1)
	_diff_opt.add_theme_font_size_override("font_size", 15)
	JapaneseUiTheme.apply_urushi_button(_diff_opt, Color.WHITE, 14, 6, false, false)
	cfg.add_child(_diff_opt)

	cfg.add_child(_make_washi_field_label("Число кланов"))
	_players_opt = OptionButton.new()
	_players_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_opt.custom_minimum_size = Vector2(0.0, 40.0)
	for pc in [2, 3, 4, 5]:
		_players_opt.add_item(JapaneseUiTheme.format_clan_count(pc), pc)
	_players_opt.select(0)
	_players_opt.add_theme_font_size_override("font_size", 15)
	JapaneseUiTheme.apply_urushi_button(_players_opt, Color.WHITE, 14, 6, false, false)
	cfg.add_child(_players_opt)

	_reveal_check = CheckBox.new()
	_reveal_check.text = "Открыть карту"
	_reveal_check.focus_mode = Control.FOCUS_NONE
	_reveal_check.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	JapaneseUiTheme.make_washi_checkbox_icons(_reveal_check)
	_reveal_check.add_theme_font_size_override("font_size", 15)
	_reveal_check.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_INK)
	_reveal_check.add_theme_color_override("font_hover_color", JapaneseUiTheme.COL_CRIMSON_INK)
	_reveal_check.add_theme_color_override("font_pressed_color", JapaneseUiTheme.COL_CRIMSON_INK)
	_reveal_check.add_theme_color_override("font_hover_pressed_color", JapaneseUiTheme.COL_CRIMSON_INK)
	body.add_child(_reveal_check)

	# Primary Vermilion Hanko CTA
	var cta := Button.new()
	cta.text = "Начать поход"
	cta.custom_minimum_size = Vector2(280.0, 54.0)
	cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cta.add_theme_font_size_override("font_size", 20)
	JapaneseUiTheme.apply_hanko_button(cta, 26, 8, Color.WHITE, true)
	cta.pressed.connect(func() -> void: _launch_match("skirmish"))
	body.add_child(cta)


func _build_training_page() -> void:
	var sh := _build_washi_setup_shell("PageTraining", "Тренировка", "修練")
	_training_page = sh["page"] as Control
	var body := sh["body"] as VBoxContainer

	var refs := _populate_clan_picker(body, _training_clan_btns)
	_training_unit_icon = refs["unit_icon"] as TextureRect
	_training_clan_title = refs["title"] as Label
	_training_clan_unique = refs["unique"] as Label
	_training_clan_bonuses = refs["bonuses"] as Label

	body.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.66, 0.36, 0.14, 0.65)))

	# Clean editorial Training briefing on warm parchment
	var info_box := PanelContainer.new()
	var ist := StyleBoxFlat.new()
	ist.bg_color = Color(0.945, 0.896, 0.796, 0.92)
	ist.border_color = Color(0.62, 0.48, 0.28, 0.55)
	ist.set_border_width_all(1)
	ist.set_corner_radius_all(8)
	ist.set_content_margin_all(14)
	info_box.add_theme_stylebox_override("panel", ist)
	body.add_child(info_box)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	info_box.add_child(iv)

	var ititle := Label.new()
	ititle.text = "Свободная долина для испытаний"
	JapaneseUiTheme.style_display_label(ititle, 17, JapaneseUiTheme.COL_SUMI_INK, false)
	iv.add_child(ititle)

	var idesc := Label.new()
	idesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	idesc.text = "Призывайте любых воинов, героев и демонов, испытывайте Небесную Кисть Аматэрасу и пути Кармы в удобном темпе. Панель песочницы всегда под рукой в правом верхнем углу."
	idesc.add_theme_constant_override("line_spacing", 3)
	JapaneseUiTheme.style_sumi_label(idesc, 14, JapaneseUiTheme.COL_SUMI_SUB, false)
	iv.add_child(idesc)

	var cta := Button.new()
	cta.text = "Начать тренировку"
	cta.custom_minimum_size = Vector2(280.0, 54.0)
	cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cta.add_theme_font_size_override("font_size", 20)
	JapaneseUiTheme.apply_hanko_button(cta, 26, 8, Color.WHITE, true)
	cta.pressed.connect(func() -> void: _launch_match("training"))
	body.add_child(cta)


func _make_washi_field_label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.custom_minimum_size = Vector2(180.0, 0.0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_sumi_label(l, 15, JapaneseUiTheme.COL_SUMI_INK, true)
	return l


# =============================================================================
# 6. Dedicated Page State Machine & Clan Live Preview
# =============================================================================

func _switch_page(target: int, instant: bool = false) -> void:
	_active_page = target

	# Hide ALL page containers first (STRICT single-page guarantee!)
	if _home_page != null:
		_home_page.visible = (target == MenuPage.HOME)
	if _skirmish_page != null:
		_skirmish_page.visible = (target == MenuPage.SKIRMISH)
	if _training_page != null:
		_training_page.visible = (target == MenuPage.TRAINING)
	if _settings_modal != null and target != MenuPage.SETTINGS:
		_settings_modal.visible = false
	if _mp_lobby != null and target != MenuPage.MULTIPLAYER:
		_mp_lobby.visible = false

	# Smoothly reframe the living 3D sanctuary to match the active page composition
	if target == MenuPage.HOME:
		_cam_look_x_target = -1.35
	elif target == MenuPage.SKIRMISH or target == MenuPage.TRAINING:
		_cam_look_x_target = 1.95
	else:
		_cam_look_x_target = 0.0

	if instant:
		_cam_look_x = _cam_look_x_target

	if target == MenuPage.HOME:
		if not instant:
			JapaneseUiTheme.reveal_modal_centered(_home_page, 0.20)
	elif target == MenuPage.SKIRMISH:
		_refresh_clan_visuals()
		if not instant:
			JapaneseUiTheme.reveal_modal_centered(_skirmish_page, 0.18)
	elif target == MenuPage.TRAINING:
		_refresh_clan_visuals()
		if not instant:
			JapaneseUiTheme.reveal_modal_centered(_training_page, 0.18)
	elif target == MenuPage.SETTINGS:
		if _settings_modal != null:
			_settings_modal.open_settings()
	elif target == MenuPage.MULTIPLAYER:
		_open_multiplayer_lobby()


func _refresh_clan_visuals() -> void:
	for cd in CLAN_DEFS:
		var ckey: String = str(cd["key"])
		var is_sel := (ckey == _selected_civ)
		var col := Color.html(str(cd["color"]))

		for bmap in [_skirmish_clan_btns, _training_clan_btns]:
			if bmap.has(ckey):
				var b: Button = bmap[ckey]
				JapaneseUiTheme.apply_washi_button(b, is_sel, col, 6, 8)

		if is_sel:
			var utex := GameSettings.load_icon(str(cd["unit_icon"]))
			var full_title := "%s  ·  %s" % [str(cd["name"]), str(cd["kanji"])]
			var uniq_str := "Уникальный воин: %s" % str(cd["unique"])
			var bon_str := str(cd["bonuses"])

			if _skirmish_unit_icon != null:
				_skirmish_unit_icon.texture = utex
				_skirmish_clan_title.text = full_title
				_skirmish_clan_unique.text = uniq_str
				_skirmish_clan_bonuses.text = bon_str
			if _training_unit_icon != null:
				_training_unit_icon.texture = utex
				_training_clan_title.text = full_title
				_training_clan_unique.text = uniq_str
				_training_clan_bonuses.text = bon_str

			# Live-tint the 3D Samurai Guard's armor & clan war banner in the valley!
			for smat in _samurai_clan_mats:
				if is_instance_valid(smat):
					smat.set_shader_parameter("u_player_color", col)
			if _banner_mat != null:
				_banner_mat.albedo_color = col


func _open_multiplayer_lobby() -> void:
	if _mp_lobby == null:
		_mp_lobby = MULTIPLAYER_LOBBY_SCRIPT.new() as Control
		if _ui_layer != null:
			_ui_layer.add_child(_mp_lobby)
		else:
			add_child(_mp_lobby)
		if _mp_lobby.has_signal("match_started"):
			_mp_lobby.match_started.connect(_on_mp_match_started)
		if _mp_lobby.has_signal("closed"):
			_mp_lobby.closed.connect(func() -> void:
				if _active_page == MenuPage.MULTIPLAYER:
					_switch_page(MenuPage.HOME)
			)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and _mp_lobby.has_method("set_network_manager"):
		_mp_lobby.set_network_manager(nm)
	if _mp_lobby.has_method("open_modal"):
		_mp_lobby.open_modal()


func _on_mp_match_started(init_dict: Dictionary) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("taiko_boom", 0.0, 0.02, 50)

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.mode = "skirmish"
		gs.target_scene = "res://scenes/main_battlefield.tscn"
		gs.difficulty = str(init_dict.get("difficulty", "normal"))
		gs.player_count = int(init_dict.get("map_player_count", 2))
		gs.reveal_map = bool(init_dict.get("reveal_map", false))
		gs.seed = int(init_dict.get("seed", gs.seed))
		gs.start_at_night = false
		var slot_civs: Variant = init_dict.get("slot_civs", [])
		var my_team: int = int(init_dict.get("your_team", 0))
		if slot_civs is PackedStringArray and my_team >= 0 and my_team < (slot_civs as PackedStringArray).size():
			gs.player_civ = str((slot_civs as PackedStringArray)[my_team])
		elif slot_civs is Array and my_team >= 0 and my_team < (slot_civs as Array).size():
			gs.player_civ = str((slot_civs as Array)[my_team])

	get_tree().change_scene_to_file("res://scenes/main_battlefield.tscn")


func _launch_match(mode_name: String) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("taiko_boom", 0.0, 0.02, 50)

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.player_civ = _selected_civ
		gs.mode = mode_name
		gs.target_scene = "res://scenes/main_battlefield.tscn"
		gs.start_at_night = false
		gs.seed = 1337 + (Time.get_ticks_msec() % 8999)
		if mode_name == "training":
			gs.difficulty = "easy"
			gs.player_count = 2
			gs.reveal_map = true
		else:
			var diffs := ["easy", "normal", "hard"]
			gs.difficulty = diffs[clampi(_diff_opt.selected if _diff_opt != null else 1, 0, 2)]
			gs.player_count = _players_opt.get_selected_id() if _players_opt != null else 2
			gs.reveal_map = _reveal_check.button_pressed if _reveal_check != null else false

	get_tree().change_scene_to_file("res://scenes/main_battlefield.tscn")


func _on_graphics_preset_changed(_idx: int) -> void:
	_apply_preset()


func _apply_preset() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.apply_to_scene(get_viewport(), _env, _sun, _sobel_mat, null, _water_mat)
	# Keep the sunlit Miyazaki morning valley crisp & luminous!
	if _env != null:
		_env.volumetric_fog_enabled = false
		_env.fog_enabled = true
		_env.fog_light_color = Color.html("#8ECAF0")
		_env.fog_density = 0.00018
		_env.fog_aerial_perspective = 0.04
		_env.glow_bloom = 0.035


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)
