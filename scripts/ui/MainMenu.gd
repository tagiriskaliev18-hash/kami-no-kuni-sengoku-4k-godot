extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Main Menu + Live 3D Ukiyo-e Shrine Diorama
# Features:
#   - Live 3D rotating Sengoku Torii shrine, Hokusai pond, lanterns & sakura petals
#   - All 5 Clans (Oda / Takeda / Tokugawa / Iga / Uesugi) with PNG emblems & unique units
#   - 4 Modes: Skirmish (2-5), Training, 4K Showcase Arena, Stress Test 4K (400+ units)
#   - Difficulty, Player Count, Reveal Map, 4 Graphics Presets & Settings Modal
# =============================================================================

const CLAN_DEFS := [
	{
		"key": "oda", "name": "Клан Ода", "kanji": "織田", "color": "#c93126",
		"icon": "icons/civ_oda.png", "unit_icon": "icons/unit_oda_tanegashima.png",
		"unique": "Залповый стрелок Ода (двойной залп тэппо)",
		"bonuses": "• Асигару -20% цены · Пороховые войска +15% урона · Кузницы +15% скорости"
	},
	{
		"key": "takeda", "name": "Клан Такэда", "kanji": "武田", "color": "#d97724",
		"icon": "icons/civ_takeda.png", "unit_icon": "icons/unit_takeda_akazonae.png",
		"unique": "Алый всадник Акадзонаэ (огненный натиск)",
		"bonuses": "• Конница +20% HP и +10% скорости · Рисовые поля -25% · Дух +15%"
	},
	{
		"key": "tokugawa", "name": "Клан Токугава", "kanji": "徳川", "color": "#2458a8",
		"icon": "icons/civ_tokugawa.png", "unit_icon": "icons/unit_tokugawa_hatamoto.png",
		"unique": "Страж Хатамото (элитная броня + аура защиты)",
		"bonuses": "• Прочность зданий +10..40% по эпохам · Камень +20% · Дух святилищ +25%"
	},
	{
		"key": "iga", "name": "Клан Ига", "kanji": "伊賀", "color": "#6b38ab",
		"icon": "icons/civ_iga.png", "unit_icon": "icons/unit_iga_jonin.png",
		"unique": "Дзёнин Ига (тройной веер ядовитых кунаев)",
		"bonuses": "• Пехота +12% скорости · +8 Золота за убийство · Дымовой рывок -35% КД"
	},
	{
		"key": "uesugi", "name": "Клан Уэсуги", "kanji": "上杉", "color": "#1f7a73",
		"icon": "icons/civ_uesugi.png", "unit_icon": "icons/unit_uesugi_yamabushi.png",
		"unique": "Оммёдзи Ямабуси (духовные взрывы + исцеление)",
		"bonuses": "• Самураи/Монахи +15% HP и реген · Силы Кисти -15% стоимости · +4 Духа за килл"
	},
]

const MODE_DEFS := [
	{ "id": "skirmish",     "title": "Схватка",        "sub": "Полноценная RTS битва 2–5 кланов",   "col": Color(0.58, 0.16, 0.14) },
	{ "id": "training",     "title": "Тренировка",     "sub": "Спокойная экономика и тест героев",  "col": Color(0.18, 0.42, 0.30) },
	{ "id": "test_arena",   "title": "4K Витрина",     "sub": "Test Arena 4K · все модели и шейдеры","col": Color(0.22, 0.30, 0.50) },
	{ "id": "StressTest400","title": "Стресс-тест 4K", "sub": "400+ юнитов · 4 клана · Ночь",       "col": Color(0.46, 0.14, 0.38) },
]

var _cam: Camera3D
var _cam_angle: float = 0.35
var _env: Environment
var _sun: DirectionalLight3D
var _sobel_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _sakura: GPUParticles3D
var _settings_modal: SettingsModal

var _selected_civ: String = "oda"
var _selected_mode: String = "skirmish"
var _clan_buttons: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _clan_detail_lbl: Label
var _clan_unit_icon: TextureRect
var _diff_opt: OptionButton
var _players_opt: OptionButton
var _preset_opt: OptionButton
var _reveal_check: CheckBox


func _ready() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		_selected_civ = str(gs.player_civ)
		_selected_mode = str(gs.mode)
		if gs.has_signal("graphics_preset_changed"):
			gs.graphics_preset_changed.connect(_on_graphics_preset_changed)

	_build_3d_diorama()
	_build_menu_ui()
	_apply_preset()
	_refresh_selection_visuals()


func _process(delta: float) -> void:
	_cam_angle += delta * 0.11
	if _cam != null:
		var r := 17.8
		_cam.position = Vector3(sin(_cam_angle) * r, 5.2 + sin(_cam_angle * 0.7) * 0.45, cos(_cam_angle) * r)
		_cam.look_at(Vector3(0.0, 2.75, 0.0), Vector3.UP)
	if _water_mat != null:
		_water_mat.set_shader_parameter("sim_time", Time.get_ticks_msec() * 0.001)


# =============================================================================
# 1. Live 3D Rotating Sengoku Shrine Diorama Background
# =============================================================================

func _build_3d_diorama() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.20, 0.44)
	sky_mat.sky_horizon_color = Color(0.96, 0.56, 0.34)
	sky_mat.ground_bottom_color = Color(0.10, 0.12, 0.18)
	sky_mat.ground_horizon_color = Color(0.55, 0.36, 0.32)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.08
	_env.glow_enabled = true
	_env.glow_bloom = 0.22
	_env.sdfgi_enabled = true
	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_density = 0.0055
	_env.volumetric_fog_albedo = Color(1.0, 0.72, 0.54)

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-24.0, -48.0, 0.0)
	_sun.light_color = Color(1.0, 0.62, 0.36)
	_sun.light_energy = 2.4
	_sun.shadow_enabled = true
	add_child(_sun)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.current = true
	add_child(_cam)

	var sobel_shader := load("res://shaders/sobel_ink_post.gdshader") as Shader
	if sobel_shader != null:
		var q := QuadMesh.new(); q.size = Vector2(2, 2); q.flip_faces = true
		_sobel_mat = ShaderMaterial.new()
		_sobel_mat.shader = sobel_shader
		var qmi := MeshInstance3D.new()
		qmi.mesh = q; qmi.material_override = _sobel_mat
		qmi.extra_cull_margin = 16384.0
		qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cam.add_child(qmi)

	var factory := ProceduralModelFactory.new()

	# Sacred island pedestal + Hokusai shimmering lake
	var island := MeshInstance3D.new()
	var icyl := CylinderMesh.new(); icyl.top_radius = 9.0; icyl.bottom_radius = 12.0; icyl.height = 2.2; icyl.radial_segments = 24
	island.mesh = icyl
	island.material_override = factory.make_comic_material(Color(0.28, 0.52, 0.24), false, Color.WHITE, false, 0.85, 0.02)
	island.position = Vector3(0.0, -0.8, 0.0)
	add_child(island)

	var water := MeshInstance3D.new()
	var wp := PlaneMesh.new(); wp.size = Vector2(160.0, 160.0); wp.subdivide_width = 48; wp.subdivide_depth = 48
	water.mesh = wp
	var wsh := load("res://shaders/hokusai_water_4k.gdshader") as Shader
	if wsh != null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = wsh
		_water_mat.set_shader_parameter("sky_reflect_color", Color(0.92, 0.54, 0.36))
		water.material_override = _water_mat
	water.position = Vector3(0.0, -0.35, 0.0)
	add_child(water)

	# Monumental Vermilion Torii Gate (uses AAA prop_torii_gate.tscn if imported) + Flanking Stone Lanterns
	var torii_prefab := factory.find_prefab("prop_torii_gate")
	if torii_prefab != null:
		var tnode := torii_prefab.instantiate() as Node3D
		if tnode != null:
			tnode.position = Vector3(0.0, 0.25, 0.0)
			tnode.scale = Vector3.ONE * 1.28
			add_child(tnode)
	else:
		var vermilion := factory.make_comic_material(Color(0.88, 0.14, 0.10), false, Color.WHITE, true, 0.40, 0.10)
		var lacquer := factory.make_comic_material(Color(0.08, 0.07, 0.12), false, Color.WHITE, false, 0.30, 0.20)
		var gold := factory.make_comic_material(Color(0.98, 0.78, 0.22), false, Color.WHITE, false, 0.24, 0.80, Color(1.0, 0.72, 0.20), 0.9)
		for sx in [-3.0, 3.0]:
			var p := MeshInstance3D.new()
			var pc := CylinderMesh.new(); pc.top_radius = 0.28; pc.bottom_radius = 0.34; pc.height = 6.8
			p.mesh = pc; p.material_override = vermilion; p.position = Vector3(sx, 3.4, 0.0)
			add_child(p)
		var top := MeshInstance3D.new()
		var tb := BoxMesh.new(); tb.size = Vector3(9.4, 0.52, 0.72)
		top.mesh = tb; top.material_override = lacquer; top.position = Vector3(0.0, 6.95, 0.0)
		add_child(top)
		var bar := MeshInstance3D.new()
		var bb := BoxMesh.new(); bb.size = Vector3(8.0, 0.36, 0.36)
		bar.mesh = bb; bar.material_override = vermilion; bar.position = Vector3(0.0, 5.55, 0.0)
		add_child(bar)
		var plaque := MeshInstance3D.new()
		var pb := BoxMesh.new(); pb.size = Vector3(0.9, 1.2, 0.18)
		plaque.mesh = pb; plaque.material_override = gold; plaque.position = Vector3(0.0, 6.2, 0.0)
		add_child(plaque)

	# Flanking Stone Lanterns + Warm OmniLights
	var lantern_prefab := factory.find_prefab("prop_stone_lantern")
	for lp in [Vector3(-4.6, 0.3, 3.2), Vector3(4.6, 0.3, 3.2), Vector3(0.0, 0.3, -4.5)]:
		if lantern_prefab != null:
			var lnode := lantern_prefab.instantiate() as Node3D
			if lnode != null:
				lnode.position = lp
				add_child(lnode)
		var omni := OmniLight3D.new()
		omni.position = lp + Vector3(0.0, 1.65, 0.0)
		omni.light_color = Color(1.0, 0.66, 0.28)
		omni.light_energy = 4.2
		omni.omni_range = 14.0
		add_child(omni)

	# Floating Notched Japanese Sakura Petals
	_sakura = GPUParticles3D.new()
	_sakura.amount = 2400
	_sakura.lifetime = 8.0
	_sakura.preprocess = 2.0
	_sakura.position = Vector3(0.0, 12.0, 0.0)
	_sakura.visibility_aabb = AABB(Vector3(-30, -14, -30), Vector3(60, 30, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24.0, 4.0, 24.0)
	pm.direction = Vector3(0.8, -0.45, 0.3)
	pm.spread = 28.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.3, -0.9, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.angular_velocity_min = -150.0
	pm.angular_velocity_max = 150.0
	pm.scale_min = 0.75
	pm.scale_max = 1.35
	pm.color = Color(1.0, 0.76, 0.88)
	_sakura.process_material = pm
	var pq := QuadMesh.new(); pq.size = Vector2(0.22, 0.24)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var psm := ShaderMaterial.new()
		psm.shader = petal_sh
		pq.material = psm
	else:
		var pqm := StandardMaterial3D.new()
		pqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pqm.cull_mode = BaseMaterial3D.CULL_DISABLED
		pqm.albedo_color = Color(1.0, 0.78, 0.88)
		pq.material = pqm
	_sakura.draw_pass_1 = pq
	add_child(_sakura)


# =============================================================================
# 2. 4K Ukiyo-e Washi Main Menu UI (Framing the Center 3D Shrine Diorama)
# =============================================================================

func _build_menu_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 22)
	layer.add_child(margin)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 14)
	margin.add_child(main_v)

	# Title Crest Header (compact translucent lacquer banner)
	var header_p := PanelContainer.new()
	header_p.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.06, 0.12, 0.76), Color(0.95, 0.76, 0.32, 0.92)))
	main_v.add_child(header_p)

	var header_v := VBoxContainer.new()
	header_v.add_theme_constant_override("separation", 2)
	header_p.add_child(header_v)

	var title := Label.new()
	title.text = "神の国 · KAMI NO KUNI: SENGOKU LEGENDS — 4K AAA REMASTER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.50))
	header_v.add_child(title)

	var sub := Label.new()
	sub.text = "Эпоха Сэнгоку · 5 Кланов · 3 Легендарных Героя · 4 Демона · Небесная Кисть · Forward+ Vulkan 4K"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.92, 0.86, 0.76))
	header_v.add_child(sub)

	# Middle split: Left = Compact 5 Clan Selector, Center = Open 3D Torii Diorama Viewport, Right = Modes & Launch
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	main_v.add_child(split)

	# LEFT PANEL: 5 CLANS (docked cleanly at bottom-left, translucent 0.78)
	var clan_panel := PanelContainer.new()
	clan_panel.custom_minimum_size = Vector2(468, 0)
	clan_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	clan_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	clan_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.06, 0.12, 0.78), Color(0.88, 0.70, 0.30, 0.90)))
	split.add_child(clan_panel)

	var clan_v := VBoxContainer.new()
	clan_v.add_theme_constant_override("separation", 10)
	clan_panel.add_child(clan_v)

	var c_hdr := Label.new()
	c_hdr.text = "ВЫБЕРИТЕ КЛАН СЭНГОКУ"
	c_hdr.add_theme_font_size_override("font_size", 16)
	c_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	clan_v.add_child(c_hdr)

	var clan_grid := GridContainer.new()
	clan_grid.columns = 5
	clan_grid.add_theme_constant_override("h_separation", 6)
	clan_v.add_child(clan_grid)

	for cd in CLAN_DEFS:
		var ckey: String = str(cd["key"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(82, 108)
		btn.text = "%s\n%s" % [str(cd["kanji"]), str(cd["name"]).replace("Клан ", "")]
		btn.icon = GameSettings.load_icon(str(cd["icon"]))
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.expand_icon = true
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
		btn.pressed.connect(func() -> void:
			_selected_civ = ckey
			_play_click()
			_refresh_selection_visuals()
		)
		clan_grid.add_child(btn)
		_clan_buttons[ckey] = btn

	# Selected clan detail card with unique unit PNG icon
	var detail_p := PanelContainer.new()
	detail_p.custom_minimum_size = Vector2(0, 104)
	detail_p.add_theme_stylebox_override("panel", _panel_style(Color(0.13, 0.09, 0.16, 0.78), Color(0.84, 0.66, 0.30, 0.70)))
	clan_v.add_child(detail_p)

	var detail_h := HBoxContainer.new()
	detail_h.add_theme_constant_override("separation", 12)
	detail_p.add_child(detail_h)

	_clan_unit_icon = TextureRect.new()
	_clan_unit_icon.custom_minimum_size = Vector2(76, 76)
	_clan_unit_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clan_unit_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_h.add_child(_clan_unit_icon)

	_clan_detail_lbl = Label.new()
	_clan_detail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clan_detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clan_detail_lbl.add_theme_font_size_override("font_size", 13)
	_clan_detail_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	detail_h.add_child(_clan_detail_lbl)

	# OPEN CENTER VIEWPORT WINDOW: reveals the live 3D Torii shrine, Hokusai pond & sakura petals!
	var center_window := Control.new()
	center_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(center_window)

	# RIGHT PANEL: MODES & SETTINGS (docked cleanly at bottom-right, translucent 0.78)
	var right_p := PanelContainer.new()
	right_p.custom_minimum_size = Vector2(416, 0)
	right_p.size_flags_horizontal = Control.SIZE_SHRINK_END
	right_p.size_flags_vertical = Control.SIZE_SHRINK_END
	right_p.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.06, 0.12, 0.78), Color(0.88, 0.70, 0.30, 0.90)))
	split.add_child(right_p)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 9)
	right_p.add_child(rv)

	var m_hdr := Label.new()
	m_hdr.text = "РЕЖИМ ИГРЫ И ПАРАМЕТРЫ"
	m_hdr.add_theme_font_size_override("font_size", 16)
	m_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	rv.add_child(m_hdr)

	var mode_grid := GridContainer.new()
	mode_grid.columns = 2
	mode_grid.add_theme_constant_override("h_separation", 8)
	mode_grid.add_theme_constant_override("v_separation", 8)
	rv.add_child(mode_grid)

	for md in MODE_DEFS:
		var mid: String = str(md["id"])
		var mb := Button.new()
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(180, 54)
		mb.text = "%s\n%s" % [str(md["title"]), str(md["sub"])]
		mb.add_theme_font_size_override("font_size", 12)
		mb.add_theme_color_override("font_color", Color(0.99, 0.96, 0.88))
		mb.pressed.connect(func() -> void:
			_selected_mode = mid
			_play_click()
			_refresh_selection_visuals()
		)
		mode_grid.add_child(mb)
		_mode_buttons[mid] = mb

	var cfg_grid := GridContainer.new()
	cfg_grid.columns = 2
	cfg_grid.add_theme_constant_override("h_separation", 12)
	cfg_grid.add_theme_constant_override("v_separation", 8)
	rv.add_child(cfg_grid)

	cfg_grid.add_child(_mk_lbl("Сложность ИИ:"))
	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Лёгкая (Easy)", 0)
	_diff_opt.add_item("Обычная (Normal)", 1)
	_diff_opt.add_item("Сложная (Hard)", 2)
	_diff_opt.select(1)
	cfg_grid.add_child(_diff_opt)

	cfg_grid.add_child(_mk_lbl("Число кланов:"))
	_players_opt = OptionButton.new()
	for pc in [2, 3, 4, 5]:
		_players_opt.add_item("%d клана(ов)" % pc, pc)
	_players_opt.select(0)
	cfg_grid.add_child(_players_opt)

	cfg_grid.add_child(_mk_lbl("Графика 4K:"))
	_preset_opt = OptionButton.new()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		for sp in gs.PRESET_SPECS:
			_preset_opt.add_item(str(sp["name_ru"]), int(sp["index"]))
		_preset_opt.select(int(gs.graphics_preset))
	_preset_opt.item_selected.connect(func(idx: int) -> void:
		if gs != null:
			gs.set_graphics_preset(idx)
	)
	cfg_grid.add_child(_preset_opt)

	_reveal_check = CheckBox.new()
	_reveal_check.text = "Открыть всю карту (без Тумана войны)"
	rv.add_child(_reveal_check)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 12)
	rv.add_child(action_row)

	var cfg_btn := Button.new()
	cfg_btn.text = "Настройки"
	cfg_btn.custom_minimum_size = Vector2(138, 54)
	cfg_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.20, 0.17, 0.28), Color(0.86, 0.70, 0.30)))
	cfg_btn.add_theme_font_size_override("font_size", 16)
	cfg_btn.pressed.connect(func() -> void: _settings_modal.open_modal())
	action_row.add_child(cfg_btn)

	var launch_btn := Button.new()
	launch_btn.text = "В БОЙ · НАЧАТЬ ПОХОД"
	launch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch_btn.custom_minimum_size = Vector2(220, 54)
	launch_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.72, 0.16, 0.14), Color(1.0, 0.86, 0.36)))
	launch_btn.add_theme_stylebox_override("hover", _panel_style(Color(0.86, 0.22, 0.18), Color(1.0, 0.94, 0.54)))
	launch_btn.add_theme_font_size_override("font_size", 20)
	launch_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	launch_btn.pressed.connect(_on_launch_pressed)
	action_row.add_child(launch_btn)

	_settings_modal = SettingsModal.new(false)
	layer.add_child(_settings_modal)


func _refresh_selection_visuals() -> void:
	for cd in CLAN_DEFS:
		var ckey: String = str(cd["key"])
		var btn: Button = _clan_buttons[ckey]
		var is_sel := (ckey == _selected_civ)
		var col := Color.html(str(cd["color"]))
		var bg := col.darkened(0.32) if is_sel else Color(0.14, 0.11, 0.18, 0.92)
		var border := Color(1.0, 0.88, 0.38) if is_sel else Color(0.50, 0.42, 0.30, 0.7)
		btn.add_theme_stylebox_override("normal", _panel_style(bg, border))
		if is_sel:
			_clan_unit_icon.texture = GameSettings.load_icon(str(cd["unit_icon"]))
			_clan_detail_lbl.text = "%s (%s)\nУникальный отряд: %s\n%s" % [
				str(cd["name"]), str(cd["kanji"]), str(cd["unique"]), str(cd["bonuses"])
			]

	for md in MODE_DEFS:
		var mid: String = str(md["id"])
		var mb: Button = _mode_buttons[mid]
		var is_sel := (mid == _selected_mode)
		var base_col: Color = md["col"]
		var bg := base_col if is_sel else Color(0.14, 0.12, 0.19, 0.92)
		var border := Color(1.0, 0.88, 0.38) if is_sel else Color(0.48, 0.42, 0.32, 0.65)
		mb.add_theme_stylebox_override("normal", _panel_style(bg, border))


func _on_launch_pressed() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("taiko_boom", 0.0, 0.02, 50)

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.player_civ = _selected_civ
		var diffs := ["easy", "normal", "hard"]
		gs.difficulty = diffs[clampi(_diff_opt.selected, 0, 2)]
		gs.player_count = _players_opt.get_selected_id()
		gs.reveal_map = _reveal_check.button_pressed
		gs.start_at_night = false
		gs.seed = 1337 + (Time.get_ticks_msec() % 8999)

		if _selected_mode == "test_arena":
			gs.target_scene = "res://scenes/test_arena_4k.tscn"
			get_tree().change_scene_to_file("res://scenes/test_arena_4k.tscn")
			return
		elif _selected_mode == "StressTest400":
			gs.configure_stress_test()
		else:
			gs.mode = _selected_mode
			gs.target_scene = "res://scenes/main_battlefield.tscn"

	get_tree().change_scene_to_file("res://scenes/main_battlefield.tscn")


func _on_graphics_preset_changed(idx: int) -> void:
	if _preset_opt != null and _preset_opt.selected != idx:
		_preset_opt.select(idx)
	_apply_preset()


func _apply_preset() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.apply_to_scene(get_viewport(), _env, _sun, _sobel_mat, null, _water_mat)


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	st.set_content_margin_all(12)
	return st


func _mk_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(0.94, 0.88, 0.78))
	return l


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)
