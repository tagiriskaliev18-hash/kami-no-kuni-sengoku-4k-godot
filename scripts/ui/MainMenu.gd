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
	{ "id": "skirmish",     "title": "Схватка",        "sub": "Полноценная RTS битва 2–5 кланов",      "col": Color(0.58, 0.16, 0.14) },
	{ "id": "training",     "title": "Тренировка",     "sub": "Песочница всех отрядов и тест героев",  "col": Color(0.18, 0.42, 0.30) },
	{ "id": "test_arena",   "title": "Витрина 3D",     "sub": "Галерея моделей, шейдеров и анимаций",  "col": Color(0.22, 0.30, 0.50) },
	{ "id": "StressTest400","title": "Стресс-тест",    "sub": "400+ юнитов · 4 клана · Ночной бой",    "col": Color(0.46, 0.14, 0.38) },
]

var _cam: Camera3D
var _cam_time: float = 0.0
var _env: Environment
var _sun: DirectionalLight3D
var _sobel_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _sakura: GPUParticles3D
var _lantern_lights: Array[OmniLight3D] = []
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
	_cam_time += delta
	if _cam != null:
		# Cinematic hero shrine framing: graceful ±24 deg sway facing the Vermilion Torii & Mount Fuji
		var yaw := sin(_cam_time * 0.16) * 0.42
		var r := 16.2 + sin(_cam_time * 0.11) * 0.85
		var cam_y := 3.65 + sin(_cam_time * 0.21) * 0.28
		_cam.position = Vector3(sin(yaw) * r, cam_y, cos(yaw) * r)
		_cam.look_at(Vector3(0.0, 2.85, -0.4), Vector3.UP)
	if _water_mat != null:
		_water_mat.set_shader_parameter("sim_time", _cam_time)
	for i in range(_lantern_lights.size()):
		var lt := _lantern_lights[i]
		if is_instance_valid(lt):
			lt.light_energy = 2.6 + 0.45 * sin(_cam_time * 6.4 + float(i) * 2.1) + 0.2 * sin(_cam_time * 12.8 + float(i))


# =============================================================================
# 1. Live 3D Ukiyo-e Sengoku Shrine Sanctuary Diorama
# =============================================================================

func _build_3d_diorama() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.11, 0.14, 0.36)
	sky_mat.sky_horizon_color = Color(0.95, 0.46, 0.28)
	sky_mat.ground_bottom_color = Color(0.08, 0.10, 0.18)
	sky_mat.ground_horizon_color = Color(0.36, 0.22, 0.32)
	sky_mat.sun_angle_max = 16.0
	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.06
	_env.tonemap_white = 1.18
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.56
	_env.glow_enabled = true
	_env.glow_intensity = 0.40
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 1.38
	_env.sdfgi_enabled = false
	_env.ssao_enabled = true
	_env.ssao_radius = 1.3
	_env.ssao_intensity = 1.55
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.86, 0.50, 0.42)
	_env.fog_density = 0.0012
	_env.fog_aerial_perspective = 0.32

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-24.0, -32.0, 0.0)
	_sun.light_color = Color(1.0, 0.80, 0.56)
	_sun.light_energy = 2.05
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.03
	_sun.shadow_blur = 1.5
	add_child(_sun)

	# Cool Hiroshige indigo rim fill from behind-right so shadows read deep indigo-blue, never muddy grey
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, 145.0, 0.0)
	fill.light_color = Color(0.55, 0.68, 0.98)
	fill.light_energy = 0.42
	fill.shadow_enabled = false
	add_child(fill)

	_cam = Camera3D.new()
	_cam.fov = 36.0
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

	# 1. Layered Sanctuary Mound (mossy olive grass + dark volcanic rock shore cliff)
	var shore := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 10.6; scyl.bottom_radius = 13.8; scyl.height = 1.8; scyl.radial_segments = 32
	shore.mesh = scyl
	shore.material_override = factory.make_comic_material(Color(0.32, 0.30, 0.28), false, Color.WHITE, false, 0.92, 0.04)
	shore.position = Vector3(0.0, -1.05, 0.0)
	add_child(shore)

	var island := MeshInstance3D.new()
	var icyl := CylinderMesh.new()
	icyl.top_radius = 9.8; icyl.bottom_radius = 10.8; icyl.height = 0.72; icyl.radial_segments = 32
	island.mesh = icyl
	island.material_override = factory.make_comic_material(Color(0.36, 0.47, 0.24), false, Color.WHITE, false, 0.90, 0.02)
	island.position = Vector3(0.0, -0.06, 0.0)
	add_child(island)

	# 2. Carved Granite Shrine Steps & Flagstone Sando Path running directly through the Torii Gate
	var stone_mat := factory.make_comic_material(Color(0.68, 0.65, 0.59), false, Color.WHITE, true, 0.86, 0.04)
	var dark_stone_mat := factory.make_comic_material(Color(0.46, 0.45, 0.43), false, Color.WHITE, true, 0.90, 0.04)
	for si in range(7):
		var slab := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var w := 2.95 - absf(float(si) - 3.0) * 0.08
		bm.size = Vector3(w, 0.14, 1.38)
		slab.mesh = bm
		slab.material_override = stone_mat if (si % 2 == 0) else dark_stone_mat
		var zpos := 6.6 - float(si) * 1.62
		slab.position = Vector3(sin(float(si) * 1.4) * 0.06, 0.28, zpos)
		slab.rotation.y = sin(float(si) * 2.1) * 0.025
		add_child(slab)
	# Entry stone landing steps at water's edge
	for step_i in range(3):
		var step_m := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(3.4 + float(step_i) * 0.35, 0.22, 0.75)
		step_m.mesh = sb
		step_m.material_override = dark_stone_mat
		step_m.position = Vector3(0.0, 0.16 - float(step_i) * 0.18, 8.2 + float(step_i) * 0.68)
		add_child(step_m)

	# 3. Shimmering Hokusai Twilight Lake
	var water := MeshInstance3D.new()
	var wp := PlaneMesh.new(); wp.size = Vector2(220.0, 220.0); wp.subdivide_width = 48; wp.subdivide_depth = 48
	water.mesh = wp
	var wsh := load("res://shaders/hokusai_water_4k.gdshader") as Shader
	if wsh != null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = wsh
		_water_mat.set_shader_parameter("sky_reflect_color", Color(0.88, 0.56, 0.42))
		water.material_override = _water_mat
	water.position = Vector3(0.0, -0.42, 0.0)
	add_child(water)

	# 4. Distant Layered Sumi-e Indigo Mountains & Iconic Snow-Capped Mount Fuji Silhouette
	var mtn_far_mat := factory.make_comic_material(Color(0.20, 0.21, 0.36), false, Color.WHITE, false, 0.96, 0.0)
	var mtn_mid_mat := factory.make_comic_material(Color(0.28, 0.26, 0.42), false, Color.WHITE, false, 0.95, 0.0)
	var snow_mat := factory.make_comic_material(Color(0.95, 0.88, 0.84), false, Color.WHITE, false, 0.82, 0.0)
	var fuji := MeshInstance3D.new()
	var fcone := CylinderMesh.new(); fcone.top_radius = 3.2; fcone.bottom_radius = 28.0; fcone.height = 24.0; fcone.radial_segments = 24
	fuji.mesh = fcone; fuji.material_override = mtn_far_mat
	fuji.position = Vector3(-14.0, 10.5, -72.0)
	fuji.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fuji)
	var fuji_cap := MeshInstance3D.new()
	var fcap := CylinderMesh.new(); fcap.top_radius = 3.25; fcap.bottom_radius = 10.2; fcap.height = 6.6; fcap.radial_segments = 24
	fuji_cap.mesh = fcap; fuji_cap.material_override = snow_mat
	fuji_cap.position = Vector3(-14.0, 19.3, -72.0)
	fuji_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fuji_cap)
	for mp in [
		[Vector3(34.0, 7.5, -68.0), 22.0, 16.0, mtn_far_mat],
		[Vector3(-48.0, 6.0, -60.0), 20.0, 14.0, mtn_far_mat],
		[Vector3(16.0, 4.8, -52.0), 17.0, 11.0, mtn_mid_mat],
		[Vector3(-32.0, 4.2, -46.0), 15.0, 9.5, mtn_mid_mat],
		[Vector3(52.0, 5.2, -48.0), 18.0, 11.5, mtn_mid_mat],
	]:
		var m := MeshInstance3D.new()
		var mc := CylinderMesh.new(); mc.top_radius = 1.6; mc.bottom_radius = float(mp[1]); mc.height = float(mp[2]); mc.radial_segments = 12
		m.mesh = mc; m.material_override = mp[3]
		m.position = mp[0]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)

	# 5. Monumental Vermilion Torii Gate (freshly aligned pillars & pedestals!)
	var torii_prefab := factory.find_prefab("prop_torii_gate")
	if torii_prefab != null:
		var tnode := torii_prefab.instantiate() as Node3D
		if tnode != null:
			tnode.position = Vector3(0.0, 0.28, -0.35)
			tnode.scale = Vector3.ONE * 1.28
			add_child(tnode)

	# 6. Framing Blooming Sakura Trees, Bamboo Groves & Garden Boulders
	var sakura_prefab := factory.find_prefab("tree_sakura")
	if sakura_prefab != null:
		for ts in [
			[Vector3(-5.8, 0.22, -2.2), 1.08, 0.4],
			[Vector3(6.1, 0.22, -3.1), 0.96, -1.2],
			[Vector3(-4.8, 0.18, -6.2), 0.85, 2.1],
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
		for bp in [Vector3(-4.2, 0.24, 1.8), Vector3(4.5, 0.24, 1.4), Vector3(-6.2, 0.20, 3.6), Vector3(5.8, 0.20, 4.1)]:
			var bush := bush_prefab.instantiate() as Node3D
			if bush != null:
				bush.position = bp
				bush.scale = Vector3.ONE * 0.85
				add_child(bush)

	# 7. Swaying Meadow Grass Tufts carpeting the sanctuary island
	_build_menu_grass()

	# 8. Flanking Stone Lanterns + Flickering Warm Candle OmniLights
	_lantern_lights.clear()
	var lantern_prefab := factory.find_prefab("prop_stone_lantern")
	for lp in [Vector3(-3.3, 0.28, 3.6), Vector3(3.3, 0.28, 3.6), Vector3(-3.8, 0.28, -3.8), Vector3(3.8, 0.28, -3.8)]:
		if lantern_prefab != null:
			var lnode := lantern_prefab.instantiate() as Node3D
			if lnode != null:
				lnode.position = lp
				add_child(lnode)
		var omni := OmniLight3D.new()
		omni.position = lp + Vector3(0.0, 1.55, 0.0)
		omni.light_color = Color(1.0, 0.72, 0.34)
		omni.light_energy = 2.6
		omni.omni_range = 10.5
		add_child(omni)
		_lantern_lights.append(omni)

	# 9. Floating Notched Japanese Sakura Petals
	_sakura = GPUParticles3D.new()
	_sakura.amount = 1400
	_sakura.lifetime = 8.5
	_sakura.preprocess = 2.5
	_sakura.position = Vector3(0.0, 11.0, 0.0)
	_sakura.visibility_aabb = AABB(Vector3(-28, -14, -28), Vector3(56, 28, 56))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(20.0, 3.5, 20.0)
	pm.direction = Vector3(0.75, -0.42, 0.25)
	pm.spread = 28.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.25, -0.82, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.angular_velocity_min = -140.0
	pm.angular_velocity_max = 140.0
	pm.scale_min = 0.65
	pm.scale_max = 1.15
	pm.color = Color(1.0, 0.78, 0.88)
	_sakura.process_material = pm
	var pq := QuadMesh.new(); pq.size = Vector2(0.18, 0.20)
	var petal_sh := load("res://shaders/sakura_petal.gdshader") as Shader
	if petal_sh != null:
		var psm := ShaderMaterial.new()
		psm.shader = petal_sh
		pq.material = psm
	_sakura.draw_pass_1 = pq
	add_child(_sakura)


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
	mm.instance_count = 420
	var rng := RandomNumberGenerator.new()
	rng.seed = 4077
	var idx := 0
	for _attempt in range(900):
		if idx >= 420:
			break
		var r := sqrt(rng.randf()) * 8.9
		var a := rng.randf() * TAU
		var gx := cos(a) * r
		var gz := sin(a) * r
		# Keep stone sando path clear in the center
		if absf(gx) < 1.95 and gz > -4.6 and gz < 8.5:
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
# 2. Ukiyo-e Washi & Lacquer Main Menu UI (Framing the Center 3D Shrine Diorama)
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

	# Title Crest Header (clean lacquer & gold banner — zero technical dev stamps!)
	var header_p := PanelContainer.new()
	header_p.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.055, 0.11, 0.78), Color(0.92, 0.74, 0.34, 0.90)))
	main_v.add_child(header_p)

	var header_v := VBoxContainer.new()
	header_v.add_theme_constant_override("separation", 2)
	header_p.add_child(header_v)

	var title := Label.new()
	title.text = "神の国 · KAMI NO KUNI: SENGOKU LEGENDS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.50))
	header_v.add_child(title)

	var sub := Label.new()
	sub.text = "Эпоха Сэнгоку · Пять Кланов · Три Легендарных Героя · Четыре Демона · Небесная Кисть Аматэрасу"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.92, 0.87, 0.78))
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

	var rev_box := PanelContainer.new()
	rev_box.add_theme_stylebox_override("panel", _panel_style(Color(0.13, 0.10, 0.19, 0.86), Color(0.68, 0.56, 0.34, 0.65)))
	rv.add_child(rev_box)
	_reveal_check = CheckBox.new()
	_reveal_check.text = "Открыть всю карту (без Тумана войны)"
	_reveal_check.add_theme_font_size_override("font_size", 13)
	_reveal_check.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	rev_box.add_child(_reveal_check)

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
	# Keep the Main Menu shrine diorama crystal-clear so Mount Fuji & the Vermilion Torii shine vividly!
	if _env != null:
		_env.volumetric_fog_enabled = false
		_env.fog_enabled = true
		_env.fog_density = 0.0012
		_env.glow_bloom = 0.05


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
