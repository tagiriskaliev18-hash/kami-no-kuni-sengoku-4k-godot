extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Epic 3D Ukiyo-e Shrine Sanctuary & Main Menu
# Features:
#   - Sculpted concave Mount Fuji with scalloped alpenglow snow + tiered jagged indigo ridges
#   - Glowing vermilion-gold twilight sun disc + slowly drifting golden ukiyo-e cloud ribbons
#   - Textured mossy carved granite sando steps, Hokusai pond, lanterns & 1200 sakura petals
#   - Live animated game prefabs: Dragon Kansai & Shiro soaring in figure-8 sky arc (Fly),
#     Clan Samurai Guard (Idle, live u_player_color switching per clan!), & Amaterasu Wolf (Idle + solar flames)
#   - Ornate Edo urushi-lacquer & gold kazarikanagu chrome, hanko stamps, brush dividers & spring micro-motion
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
	{ "id": "skirmish",     "title": "Схватка",        "sub": "Полноценная RTS битва 2–5 кланов",      "col": Color(0.68, 0.19, 0.16) },
	{ "id": "training",     "title": "Тренировка",     "sub": "Песочница всех отрядов и тест героев",  "col": Color(0.18, 0.46, 0.34) },
	{ "id": "test_arena",   "title": "Витрина 3D",     "sub": "Галерея моделей, шейдеров и анимаций",  "col": Color(0.22, 0.34, 0.56) },
	{ "id": "StressTest400","title": "Стресс-тест",    "sub": "400+ юнитов · 4 клана · Ночной бой",    "col": Color(0.50, 0.17, 0.42) },
]

var _cam: Camera3D
var _cam_time: float = 0.0
var _env: Environment
var _sun: DirectionalLight3D
var _sobel_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _sakura: GPUParticles3D
const MULTIPLAYER_LOBBY_SCRIPT := preload("res://scripts/net/MultiplayerLobbyModal.gd")

var _lantern_lights: Array[OmniLight3D] = []
var _ui_layer: CanvasLayer
var _settings_modal: SettingsModal
var _mp_lobby: Control

# Live 3D animated sanctuary showcase actors & sky clouds
var _dragon_shiro: Node3D
var _samurai_guard: Node3D
var _samurai_clan_mats: Array[ShaderMaterial] = []
var _banner_cloth: MeshInstance3D
var _banner_mat: StandardMaterial3D
var _wolf_guard: Node3D
var _cloud_ribbons: Array[Dictionary] = []

# Menu state & UI controls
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

var _header_panel: PanelContainer
var _clan_panel: PanelContainer
var _right_panel: PanelContainer


func _ready() -> void:
	# Clean up any stale multiplayer room when returning to Main Menu
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		nm.leave_room()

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
	_play_intro_reveal()


func _process(delta: float) -> void:
	_cam_time += delta
	if _cam != null:
		# Cinematic hero shrine framing: graceful ±22 deg sway facing Vermilion Torii, Dragon Kansai & Mount Fuji
		var yaw := sin(_cam_time * 0.15) * 0.38
		var r := 16.4 + sin(_cam_time * 0.11) * 0.75
		var cam_y := 3.55 + sin(_cam_time * 0.20) * 0.24
		_cam.position = Vector3(sin(yaw) * r, cam_y, cos(yaw) * r)
		_cam.look_at(Vector3(0.0, 2.95, -0.8), Vector3.UP)

	if _water_mat != null:
		_water_mat.set_shader_parameter("sim_time", _cam_time)

	# Flickering candle lanterns
	for i in range(_lantern_lights.size()):
		var lt := _lantern_lights[i]
		if is_instance_valid(lt):
			lt.light_energy = 2.5 + 0.42 * sin(_cam_time * 6.2 + float(i) * 2.1) + 0.18 * sin(_cam_time * 12.4 + float(i))

	# Majestic figure-eight soaring flight for Dragon Kansai & Shiro high behind the Torii gate!
	if is_instance_valid(_dragon_shiro):
		var w := 0.30
		var t := _cam_time * w + 0.75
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
			# Signed lateral curvature drives realistic banking roll into figure-8 turns
			var right_xz := Vector2(cos(yaw_d), -sin(yaw_d))
			var lat_acc := right_xz.dot(Vector2(acc.x, acc.z))
			var roll_d := clampf(lat_acc * 0.18, -0.40, 0.40)
			_dragon_shiro.rotation = Vector3(pitch_d, yaw_d, roll_d)

	# Gentle sunset breeze fluttering on the Clan Nobori war banner beside the Samurai guard
	if is_instance_valid(_banner_cloth):
		_banner_cloth.rotation.y = 0.32 + sin(_cam_time * 2.6) * 0.14 + sin(_cam_time * 5.1) * 0.05
		_banner_cloth.rotation.z = sin(_cam_time * 3.1 + 0.6) * 0.05

	# Slow poetic drift of golden Ukiyo-e kasumi cloud ribbons
	for cdict in _cloud_ribbons:
		var cnode: Node3D = cdict["node"]
		if is_instance_valid(cnode):
			var base_x: float = float(cdict["base_x"])
			var spd: float = float(cdict["speed"])
			var span: float = float(cdict["span"])
			var phase: float = float(cdict["phase"])
			cnode.position.x = base_x + sin(_cam_time * spd + phase) * span
			cnode.position.y = float(cdict["base_y"]) + cos(_cam_time * spd * 1.4 + phase) * 0.28


func _eval_dragon_path(t: float) -> Vector3:
	# Framed cleanly in the open twilight sky right above/behind the Vermilion Torii gate (never clipped by header!)
	var x := sin(t) * 6.4
	var z := -8.4 + sin(t * 2.0) * 2.8
	var y := 4.55 + cos(t * 2.0) * 0.58 + sin(t * 3.0) * 0.16
	return Vector3(x, y, z)


# =============================================================================
# 1. Live 3D Ukiyo-e Sengoku Shrine Sanctuary Diorama
# =============================================================================

func _build_3d_diorama() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.10, 0.13, 0.34)
	sky_mat.sky_horizon_color = Color(0.96, 0.47, 0.28)
	sky_mat.ground_bottom_color = Color(0.07, 0.09, 0.18)
	sky_mat.ground_horizon_color = Color(0.38, 0.23, 0.32)
	sky_mat.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.07
	_env.tonemap_white = 1.18
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.58
	_env.glow_enabled = true
	_env.glow_intensity = 0.42
	_env.glow_bloom = 0.06
	_env.glow_hdr_threshold = 1.32
	_env.sdfgi_enabled = false
	_env.ssao_enabled = true
	_env.ssao_radius = 1.3
	_env.ssao_intensity = 1.50
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.90, 0.54, 0.40)
	_env.fog_density = 0.00065
	_env.fog_aerial_perspective = 0.12

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-22.0, -30.0, 0.0)
	_sun.light_color = Color(1.0, 0.80, 0.54)
	_sun.light_energy = 2.10
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.03
	_sun.shadow_blur = 1.5
	add_child(_sun)

	# Hiroshige indigo rim fill so shadows glow luminous twilight-blue
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, 148.0, 0.0)
	fill.light_color = Color(0.54, 0.68, 0.98)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	add_child(fill)

	_cam = Camera3D.new()
	_cam.fov = 36.0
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

	# 1. Handcrafted Sanctuary Mound (volcanic basalt shore + textured mossy meadow + garden boulders)
	_build_sanctuary_island(factory)

	# 2. Textured Mossy Carved Granite Sando Steps & Approach Curbs
	_build_mossy_granite_sando()

	# 3. Shimmering Hokusai Twilight Lake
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
		_water_mat.set_shader_parameter("sky_reflect_color", Color(0.90, 0.56, 0.40))
		water.material_override = _water_mat
	water.position = Vector3(0.0, -0.42, 0.0)
	add_child(water)

	# 4. Sculpted Layered Ukiyo-e Mount Fuji, Tiered Jagged Indigo Ridges, Giant Sun Disc & Cloud Ribbons
	_build_ukiyoe_horizon()

	# 5. Monumental Vermilion Torii Gate
	var torii_prefab := factory.find_prefab("prop_torii_gate")
	if torii_prefab != null:
		var tnode := torii_prefab.instantiate() as Node3D
		if tnode != null:
			tnode.position = Vector3(0.0, 0.28, -0.35)
			tnode.scale = Vector3.ONE * 1.28
			add_child(tnode)

	# 6. Animated Living Game Models (Dragon Kansai & Shiro, Clan Samurai Guard, Amaterasu Sun Wolf!)
	_build_animated_sanctuary_actors(factory)

	# 7. Framing Blooming Sakura Trees, Bamboo Groves & Berry Bushes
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
		for bp in [Vector3(-4.6, 0.24, 1.6), Vector3(4.8, 0.24, 1.3), Vector3(-6.2, 0.20, 3.6), Vector3(5.8, 0.20, 4.1)]:
			var bush := bush_prefab.instantiate() as Node3D
			if bush != null:
				bush.position = bp
				bush.scale = Vector3.ONE * 0.85
				add_child(bush)

	# 8. Swaying Meadow Grass Tufts carpeting the sanctuary island
	_build_menu_grass()

	# 9. Flanking Stone Lanterns + Flickering Warm Candle OmniLights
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
			omni.light_color = Color(1.0, 0.72, 0.34)
			omni.light_energy = 2.5
			omni.omni_range = 10.5
			add_child(omni)
			_lantern_lights.append(omni)

	# 10. Floating Notched Japanese Sakura Petals
	_sakura = GPUParticles3D.new()
	_sakura.amount = 1200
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
	# Textured volcanic shore cliff
	var shore := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 10.6
	scyl.bottom_radius = 14.0
	scyl.height = 1.85
	scyl.radial_segments = 36
	shore.mesh = scyl
	shore.material_override = _make_procedural_rock_material(Color(0.26, 0.24, 0.25), Color(0.18, 0.28, 0.14), 77)
	shore.position = Vector3(0.0, -1.06, 0.0)
	add_child(shore)

	# Textured mossy sanctuary meadow top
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

	# Decorative mossy sanctuary garden boulders around the water edge
	var boulder_mat := _make_procedural_rock_material(Color(0.36, 0.35, 0.33), Color(0.24, 0.38, 0.17), 131)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for bi in range(14):
		var ang := float(bi) * (TAU / 14.0) + rng.randf_range(-0.14, 0.14)
		# Keep front stone entry steps open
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

	# Unused parameter guard
	if factory == null:
		pass


func _build_mossy_granite_sando() -> void:
	var granite_light := _make_procedural_granite_material(Color(0.71, 0.68, 0.62), Color(0.24, 0.37, 0.17), 301)
	var granite_dark := _make_procedural_granite_material(Color(0.52, 0.50, 0.47), Color(0.20, 0.34, 0.15), 317)
	var curb_mat := _make_procedural_granite_material(Color(0.45, 0.44, 0.42), Color(0.26, 0.40, 0.18), 331)

	# Beveled double-tier carved granite flagstone slabs running directly through the Torii Gate
	for si in range(7):
		var w := 2.95 - absf(float(si) - 3.0) * 0.08
		var zpos := 6.6 - float(si) * 1.62
		var xoff := sin(float(si) * 1.4) * 0.05
		var ry := sin(float(si) * 2.1) * 0.022

		# Lower carved plinth base (creates crisp beveled step edge)
		var base_slab := MeshInstance3D.new()
		var bm_base := BoxMesh.new()
		bm_base.size = Vector3(w + 0.14, 0.11, 1.44)
		base_slab.mesh = bm_base
		base_slab.material_override = granite_dark
		base_slab.position = Vector3(xoff, 0.255, zpos)
		base_slab.rotation.y = ry
		add_child(base_slab)

		# Upper chiseled mossy granite cap slab
		var top_slab := MeshInstance3D.new()
		var bm_top := BoxMesh.new()
		bm_top.size = Vector3(w - 0.02, 0.09, 1.30)
		top_slab.mesh = bm_top
		top_slab.material_override = granite_light if (si % 2 == 0) else granite_dark
		top_slab.position = Vector3(xoff, 0.315, zpos)
		top_slab.rotation.y = ry
		add_child(top_slab)

		# Low mossy granite curb blocks flanking the sando path
		for side in [-1.0, 1.0]:
			var curb := MeshInstance3D.new()
			var cbm := BoxMesh.new()
			cbm.size = Vector3(0.24, 0.22, 1.24)
			curb.mesh = cbm
			curb.material_override = curb_mat
			curb.position = Vector3(xoff + side * (w * 0.5 + 0.19), 0.31, zpos)
			curb.rotation.y = ry * 0.6
			add_child(curb)

	# Tiered carved granite shrine landing steps descending to the Hokusai lake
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

		# Stepped granite balustrade side-walls on the landing stairs
		for side in [-1.0, 1.0]:
			var wall := MeshInstance3D.new()
			var wb := BoxMesh.new()
			wb.size = Vector3(0.32, 0.36, 0.70)
			wall.mesh = wb
			wall.material_override = curb_mat
			wall.position = Vector3(side * (sw * 0.5 + 0.16), sy + 0.14, sz)
			add_child(wall)


func _build_ukiyoe_horizon() -> void:
	# 1. Iconic Sculpted Concave Mount Fuji with Scalloped Alpenglow Snow Cap (framed cleanly below header!)
	var fuji_mat := StandardMaterial3D.new()
	fuji_mat.vertex_color_use_as_albedo = true
	fuji_mat.roughness = 0.94
	fuji_mat.metallic = 0.0
	fuji_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var fuji := MeshInstance3D.new()
	fuji.name = "UkiyoeMountFuji"
	fuji.mesh = _build_fuji_mesh(31.0, 3.2, 18.8, 48, 20)
	fuji.material_override = fuji_mat
	fuji.position = Vector3(-13.5, -1.6, -78.0)
	fuji.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fuji)

	# 2. Tiered Jagged Ukiyo-e Indigo Mountain Ridges (Far + Mid Atmospheric Perspective Layers)
	var ridge_specs := [
		{
			"name": "FarRidgeRight", "pos": Vector3(36.0, -1.4, -74.0), "rot_y": -0.18,
			"w": 84.0, "d": 26.0, "h": 15.0, "seed": 11,
			"base_col": Color(0.20, 0.18, 0.36), "peak_col": Color(0.11, 0.14, 0.34),
		},
		{
			"name": "FarRidgeLeft", "pos": Vector3(-56.0, -1.4, -66.0), "rot_y": 0.24,
			"w": 64.0, "d": 22.0, "h": 14.0, "seed": 23,
			"base_col": Color(0.22, 0.19, 0.37), "peak_col": Color(0.12, 0.15, 0.35),
		},
		{
			"name": "MidFoothillRight", "pos": Vector3(24.0, -1.2, -52.0), "rot_y": -0.12,
			"w": 58.0, "d": 18.0, "h": 9.8, "seed": 37,
			"base_col": Color(0.28, 0.22, 0.39), "peak_col": Color(0.16, 0.18, 0.38),
		},
		{
			"name": "MidFoothillLeft", "pos": Vector3(-34.0, -1.2, -48.0), "rot_y": 0.16,
			"w": 50.0, "d": 16.0, "h": 8.6, "seed": 53,
			"base_col": Color(0.30, 0.23, 0.40), "peak_col": Color(0.18, 0.19, 0.39),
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

	# 3. Glowing Giant Vermilion-Gold Ukiyo-e Twilight Sun Disc (framed high & glowing above the indigo ridges!)
	var sun_disc := MeshInstance3D.new()
	sun_disc.name = "TwilightSunDisc"
	var sun_quad := QuadMesh.new()
	sun_quad.size = Vector2(22.0, 22.0)
	sun_disc.mesh = sun_quad
	var sun_mat := StandardMaterial3D.new()
	sun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sun_mat.albedo_texture = _make_twilight_sun_texture()
	sun_mat.albedo_color = Color(1.38, 1.06, 0.88, 1.0)
	sun_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sun_mat.fog_disabled = true
	sun_mat.render_priority = 2
	sun_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sun_disc.material_override = sun_mat
	sun_disc.position = Vector3(13.5, 14.2, -76.0)
	sun_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sun_disc)

	# 4. Floating Golden Ukiyo-e Stylized Kasumi Cloud Ribbons drifting gracefully across the foothills & twilight sky
	_cloud_ribbons.clear()
	var cloud_tex := _make_ukiyoe_cloud_texture()
	var cloud_specs := [
		{ "pos": Vector3(-16.0, 9.6, -42.0), "sz": Vector2(18.0, 2.7), "col": Color(1.0, 0.90, 0.62, 0.88), "spd": 0.08, "span": 2.4, "ph": 0.0 },
		{ "pos": Vector3(13.0, 10.2, -44.0), "sz": Vector2(20.0, 2.9), "col": Color(1.0, 0.88, 0.58, 0.86), "spd": 0.07, "span": 2.8, "ph": 1.6 },
		{ "pos": Vector3(-2.5, 7.6, -38.0),  "sz": Vector2(15.0, 2.2), "col": Color(1.0, 0.86, 0.56, 0.78), "spd": 0.11, "span": 2.0, "ph": 3.1 },
		{ "pos": Vector3(22.0, 6.8, -36.0),  "sz": Vector2(16.0, 2.4), "col": Color(1.0, 0.84, 0.54, 0.75), "spd": 0.09, "span": 2.2, "ph": 4.7 },
		{ "pos": Vector3(-24.0, 6.2, -35.0), "sz": Vector2(15.0, 2.2), "col": Color(1.0, 0.82, 0.52, 0.74), "spd": 0.10, "span": 1.8, "ph": 2.2 },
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
		cmat.fog_disabled = true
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
		# Classic concave Hokusai catenary curve for Mount Fuji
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

			# Scalloped snow tongues hugging the upper 34% of Fuji + deep indigo lower slopes
			var snow_line := 0.65 + 0.075 * sin(ang * 7.0 + 0.4) + 0.045 * cos(ang * 13.0 + 1.1)
			var snow_t := smoothstep(snow_line - 0.045, snow_line + 0.055, t)
			var base_mist := Color(0.32, 0.24, 0.38).lerp(Color(0.14, 0.17, 0.36), smoothstep(0.0, 0.48, t))
			var slope_indigo := base_mist.lerp(Color(0.18, 0.21, 0.40), smoothstep(0.45, 0.72, t))
			# Warm sunset alpenglow on the sun-facing right side of snow peak
			var sun_face := clampf(cos(ang - 0.35) * 0.5 + 0.5, 0.0, 1.0)
			var snow_col := Color(0.92, 0.89, 0.95).lerp(Color(1.0, 0.90, 0.83), sun_face * 0.78)
			ring_c.append(slope_indigo.lerp(snow_col, snow_t))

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

	# Crater rim cap
	var crater_c := Vector3(0.0, height - 0.55, 0.0)
	var crater_col := Color(0.94, 0.88, 0.86)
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
		var vz := float(iz) / float(nz) # 0..1 back-to-front
		var z := (vz - 0.5) * depth
		# Cross-ridge triangle profile peaking near vz = 0.45
		var ridge_env := sin(vz * PI)
		ridge_env = pow(maxf(0.0, ridge_env), 1.15)
		var row_p: Array[Vector3] = []
		var row_c: Array[Color] = []

		for ix in range(nx + 1):
			var vx := float(ix) / float(nx) # 0..1 left-to-right
			var x := (vx - 0.5) * width
			var end_fade := pow(maxf(0.0, sin(vx * PI)), 0.85)
			# Multi-peak jagged ridge silhouette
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
			# Warm sunset rim blush on highest jagged crests
			var crest_rim := Color(0.76, 0.48, 0.46)
			row_c.append(mist_tint.lerp(crest_rim, smoothstep(0.78, 1.0, ht) * 0.28))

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
	# A. Dragon Kansai & Shiro soaring majestically through the twilight sky!
	var shiro_prefab := factory.find_prefab("unit_hero_shiro")
	if shiro_prefab != null:
		var snode := shiro_prefab.instantiate() as Node3D
		if snode != null:
			snode.name = "ShowcaseDragonShiro"
			snode.scale = Vector3.ONE * 1.18
			snode.position = _eval_dragon_path(0.75)
			add_child(snode)
			_setup_animated_showcase_actor(snode, "Fly", 0.92)
			_dragon_shiro = snode

	# B. Noble Clan Samurai Guard standing watch left of the Torii sando steps!
	_samurai_clan_mats.clear()
	var sam_prefab := factory.find_prefab("unit_samurai")
	if sam_prefab != null:
		var gnode := sam_prefab.instantiate() as Node3D
		if gnode != null:
			gnode.name = "ShowcaseSamuraiGuard"
			gnode.position = Vector3(-2.40, 0.29, 2.05)
			gnode.rotation.y = 0.44
			gnode.scale = Vector3.ONE * 1.08
			add_child(gnode)
			_setup_animated_showcase_actor(gnode, "Idle", 1.0)
			_collect_clan_materials(gnode)
			_samurai_guard = gnode

	# Fluttering Sengoku Clan Nobori Banner pole behind-left of the Samurai guard (cleanly framed!)
	var pole := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 0.028
	pcyl.bottom_radius = 0.038
	pcyl.height = 3.05
	pole.mesh = pcyl
	pole.material_override = factory.make_comic_material(Color(0.18, 0.12, 0.09), false, Color.WHITE, false, 0.72, 0.08)
	pole.position = Vector3(-3.48, 1.80, 1.42)
	add_child(pole)

	var crossbar := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.56, 0.04, 0.04)
	crossbar.mesh = cbox
	crossbar.material_override = pole.material_override
	crossbar.position = Vector3(-3.20, 3.22, 1.42)
	add_child(crossbar)

	_banner_cloth = MeshInstance3D.new()
	var bquad := BoxMesh.new()
	bquad.size = Vector3(0.48, 1.62, 0.025)
	_banner_cloth.mesh = bquad
	_banner_mat = StandardMaterial3D.new()
	_banner_mat.albedo_color = Color.html("#c93126")
	_banner_mat.roughness = 0.76
	_banner_cloth.material_override = _banner_mat
	_banner_cloth.position = Vector3(-3.20, 2.38, 1.42)
	add_child(_banner_cloth)

	# C. Sacred Amaterasu Sun Wolf standing sentinel right of the Torii sando steps (full clear view!)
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
			wolf_glow.light_color = Color(1.0, 0.76, 0.34)
			wolf_glow.light_energy = 1.15
			wolf_glow.omni_range = 4.6
			add_child(wolf_glow)


func _setup_animated_showcase_actor(root: Node3D, preferred_clip: String, speed_scale: float = 1.0) -> void:
	var ap: AnimationPlayer = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is AnimationTree:
			# Keep AnimationTree disabled so AnimationPlayer drives real looping Fly/Idle clips!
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
# 3. Procedural PBR Surface & Sky Textures (Mossy Granite, Meadow, Sun, Clouds)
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

			# Fine granite salt-and-pepper feldspar speckles + chisel lines
			var speck := rng.randf_range(-0.085, 0.085)
			var vein := sin(vx * TAU * 3.0 + sin(vy * TAU * 2.0) * 1.4) * 0.032
			var chisel := sin(vy * TAU * 18.0 + vx * 2.0) * 0.015
			var c := Color(
				clampf(stone_col.r + speck + vein + chisel, 0.0, 1.0),
				clampf(stone_col.g + speck + vein + chisel, 0.0, 1.0),
				clampf(stone_col.b + speck * 0.92 + vein, 0.0, 1.0),
				1.0
			)
			# Natural Honshu moss creeping inward from stone edges
			var moss_noise := 0.5 + 0.5 * sin(vx * TAU * 5.0 + float(seed_val)) * cos(vy * TAU * 5.0 - float(seed_val) * 0.5)
			var moss_f := clampf((0.15 - edge_dist) * 6.5 * moss_noise, 0.0, 0.72)
			c = c.lerp(moss_col, moss_f)
			img.set_pixel(x, y, c)

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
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
	var grass_a := Color(0.30, 0.42, 0.20)
	var grass_b := Color(0.41, 0.52, 0.25)
	var soil := Color(0.28, 0.25, 0.17)
	for y in range(sz):
		var vy := float(y) / float(sz)
		for x in range(sz):
			var vx := float(x) / float(sz)
			var patch := 0.5 + 0.5 * sin(vx * TAU * 3.0 + cos(vy * TAU * 2.0)) * cos(vy * TAU * 3.0 - vx * TAU)
			var c := grass_a.lerp(grass_b, patch)
			var sp := rng.randf_range(-0.04, 0.04)
			c = c.lerp(soil, clampf(0.18 - patch * 0.18, 0.0, 0.22))
			img.set_pixel(x, y, Color(clampf(c.r + sp, 0, 1), clampf(c.g + sp, 0, 1), clampf(c.b + sp * 0.7, 0, 1), 1.0))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.92
	mat.uv1_scale = Vector3(4.0, 4.0, 4.0)
	return mat


func _make_twilight_sun_texture() -> ImageTexture:
	var sz := 192
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			# Crisp Ukiyo-e crimson-vermilion sun disc (r <= 0.46) + soft golden twilight corona
			var disc := 1.0 - smoothstep(0.42, 0.47, r)
			var corona := exp(-r * r * 5.0) * 0.56
			var alpha := clampf(maxf(disc, corona) * (1.0 - smoothstep(0.84, 1.0, r)), 0.0, 1.0)
			# Iconic Hiroshige crimson-vermilion sun disc with luminous warm gold top rim
			var vg := clampf(dy * 0.9 + 0.5, 0.0, 1.0)
			var disc_col := Color(0.99, 0.58, 0.24).lerp(Color(0.86, 0.16, 0.12), vg * 0.82)
			var halo_col := Color(1.0, 0.72, 0.34)
			var col := halo_col.lerp(disc_col, disc)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	return ImageTexture.create_from_image(img)


func _make_ukiyoe_cloud_texture() -> ImageTexture:
	# Traditional Edo golden byobu-screen horizontal scalloped cloud ribbon (kasumi)
	var w := 256
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := (float(y) + 0.5) / float(h) # 0..1
		var yc := (v - 0.5) * 2.0            # -1..1
		for x in range(w):
			var u := (float(x) + 0.5) / float(w)
			var env := pow(maxf(0.0, sin(u * PI)), 0.62)
			# Scalloped upper lobes + flat serene lower mist bank (classic ukiyo-e cloud shape!)
			var lobes := 0.55 + 0.28 * sin(u * PI * 5.0) + 0.14 * cos(u * PI * 9.0)
			var top_edge := -0.78 * env * lobes
			var bot_edge := 0.44 * env
			var inside_top := smoothstep(top_edge - 0.18, top_edge + 0.16, yc)
			var inside_bot := 1.0 - smoothstep(bot_edge - 0.14, bot_edge + 0.22, yc)
			var alpha := clampf(inside_top * inside_bot * smoothstep(0.02, 0.14, u) * (1.0 - smoothstep(0.86, 0.98, u)), 0.0, 1.0)
			# Luminous Edo folding-screen gold-leaf cloud top -> warm indigo-plum shadow rim below
			var col := Color(1.0, 0.95, 0.72).lerp(Color(0.86, 0.56, 0.36), clampf((yc + 0.55) * 0.9, 0.0, 1.0))
			if yc > bot_edge - 0.14:
				col = col.lerp(Color(0.42, 0.26, 0.34), 0.45)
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
	mm.instance_count = 420
	var rng := RandomNumberGenerator.new()
	rng.seed = 4077
	var idx := 0
	for _attempt in range(900):
		if idx >= 420:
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
# 4. Ornate Edo Urushi & Gold-Bracket Main Menu UI
# =============================================================================

func _build_menu_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_ui_layer = layer

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 20)
	layer.add_child(margin)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 12)
	margin.add_child(main_v)

	# --- Ornate Urushi-Gold Title Crest Header flanked by Vermilion Hanko Seals ---
	_header_panel = PanelContainer.new()
	_header_panel.add_theme_stylebox_override(
		"panel",
		JapaneseUiTheme.make_urushi_panel(22, 10, Color(1.0, 1.0, 1.0, 0.90))
	)
	main_v.add_child(_header_panel)

	var header_h := HBoxContainer.new()
	header_h.alignment = BoxContainer.ALIGNMENT_CENTER
	header_h.add_theme_constant_override("separation", 18)
	_header_panel.add_child(header_h)

	header_h.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(50.0, 50.0), -6.0))

	var header_v := VBoxContainer.new()
	header_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_v.add_theme_constant_override("separation", 3)
	header_h.add_child(header_v)

	var title := Label.new()
	title.text = "神の国 · KAMI NO KUNI: SENGOKU LEGENDS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.89, 0.52))
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.04, 0.92))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	header_v.add_child(title)

	var title_div := JapaneseUiTheme.make_brush_divider(9.0, Color(1.0, 0.92, 0.65, 0.92))
	title_div.custom_minimum_size = Vector2(460.0, 9.0)
	title_div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header_v.add_child(title_div)

	var sub := Label.new()
	sub.text = "Эпоха Сэнгоку · Пять Кланов · Три Легендарных Героя · Четыре Демона · Небесная Кисть Аматэрасу"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.94, 0.89, 0.80))
	header_v.add_child(sub)

	header_h.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(50.0, 50.0), 6.0))

	# --- Middle Split: Bottom-Left Clans | Wide Open 3D Shrine Sanctuary | Bottom-Right Launch Dock ---
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	main_v.add_child(split)

	# LEFT PANEL: 5 CLANS (docked cleanly at bottom-left with kazarikanagu gold corners)
	_clan_panel = PanelContainer.new()
	_clan_panel.custom_minimum_size = Vector2(478.0, 0.0)
	_clan_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_clan_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	_clan_panel.add_theme_stylebox_override(
		"panel",
		JapaneseUiTheme.make_urushi_panel(18, 16, Color(1.0, 1.0, 1.0, 0.90))
	)
	split.add_child(_clan_panel)

	var clan_v := VBoxContainer.new()
	clan_v.add_theme_constant_override("separation", 9)
	_clan_panel.add_child(clan_v)

	var c_hdr := Label.new()
	c_hdr.text = "家紋 · ВЫБЕРИТЕ КЛАН СЭНГОКУ"
	c_hdr.add_theme_font_size_override("font_size", 15)
	c_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	clan_v.add_child(c_hdr)
	clan_v.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(1.0, 0.88, 0.52, 0.82)))

	var clan_grid := GridContainer.new()
	clan_grid.columns = 5
	clan_grid.add_theme_constant_override("h_separation", 6)
	clan_v.add_child(clan_grid)

	for cd in CLAN_DEFS:
		var ckey: String = str(cd["key"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(82.0, 108.0)
		btn.text = "%s\n%s" % [str(cd["kanji"]), str(cd["name"]).replace("Клан ", "")]
		btn.icon = GameSettings.load_icon(str(cd["icon"]))
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.expand_icon = true
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
		JapaneseUiTheme.apply_urushi_button(btn, Color.WHITE, 6, 6, false, true)
		btn.pressed.connect(func() -> void:
			_selected_civ = ckey
			_play_click()
			_refresh_selection_visuals()
		)
		clan_grid.add_child(btn)
		_clan_buttons[ckey] = btn

	# Selected clan detail plaque with unique unit PNG emblem
	var detail_p := PanelContainer.new()
	detail_p.custom_minimum_size = Vector2(0.0, 104.0)
	detail_p.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.065, 0.105, 0.86), Color(0.84, 0.66, 0.30, 0.72)))
	clan_v.add_child(detail_p)

	var detail_h := HBoxContainer.new()
	detail_h.add_theme_constant_override("separation", 12)
	detail_p.add_child(detail_h)

	var unit_frame := PanelContainer.new()
	unit_frame.custom_minimum_size = Vector2(80.0, 80.0)
	unit_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unit_frame.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.035, 0.055, 0.94), Color(0.88, 0.70, 0.34, 0.85), 4))
	detail_h.add_child(unit_frame)

	_clan_unit_icon = TextureRect.new()
	_clan_unit_icon.custom_minimum_size = Vector2(70.0, 70.0)
	_clan_unit_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clan_unit_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	unit_frame.add_child(_clan_unit_icon)

	_clan_detail_lbl = Label.new()
	_clan_detail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clan_detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clan_detail_lbl.add_theme_font_size_override("font_size", 13)
	_clan_detail_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	detail_h.add_child(_clan_detail_lbl)

	# OPEN CENTER VIEWPORT WINDOW: reveals Torii gate, soaring Dragon Kansai, Samurai, Amaterasu Wolf & Fuji!
	var center_window := Control.new()
	center_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(center_window)

	# RIGHT PANEL: MODES, MATCH SETTINGS & IMPERIAL VERMILION CTA
	_right_panel = PanelContainer.new()
	_right_panel.custom_minimum_size = Vector2(454.0, 0.0)
	_right_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_right_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	_right_panel.add_theme_stylebox_override(
		"panel",
		JapaneseUiTheme.make_urushi_panel(18, 16, Color(1.0, 1.0, 1.0, 0.90))
	)
	split.add_child(_right_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 9)
	_right_panel.add_child(rv)

	var m_hdr := Label.new()
	m_hdr.text = "出陣 · РЕЖИМ ИГРЫ И ПАРАМЕТРЫ"
	m_hdr.add_theme_font_size_override("font_size", 15)
	m_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	rv.add_child(m_hdr)
	rv.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(1.0, 0.88, 0.52, 0.82)))

	var mode_grid := GridContainer.new()
	mode_grid.columns = 2
	mode_grid.add_theme_constant_override("h_separation", 8)
	mode_grid.add_theme_constant_override("v_separation", 8)
	rv.add_child(mode_grid)

	for md in MODE_DEFS:
		var mid: String = str(md["id"])
		var mb := Button.new()
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(186.0, 56.0)
		mb.text = "%s\n%s" % [str(md["title"]), str(md["sub"])]
		mb.add_theme_font_size_override("font_size", 12)
		JapaneseUiTheme.apply_urushi_button(mb, Color.WHITE, 8, 6, false, true)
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
	cfg_grid.add_theme_constant_override("v_separation", 7)
	rv.add_child(cfg_grid)

	cfg_grid.add_child(_mk_lbl("Сложность ИИ:"))
	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Лёгкая (Easy)", 0)
	_diff_opt.add_item("Обычная (Normal)", 1)
	_diff_opt.add_item("Сложная (Hard)", 2)
	_diff_opt.select(1)
	JapaneseUiTheme.apply_urushi_button(_diff_opt, Color.WHITE, 10, 4, false, false)
	cfg_grid.add_child(_diff_opt)

	cfg_grid.add_child(_mk_lbl("Число кланов:"))
	_players_opt = OptionButton.new()
	for pc in [2, 3, 4, 5]:
		_players_opt.add_item("%d клана(ов)" % pc, pc)
	_players_opt.select(0)
	JapaneseUiTheme.apply_urushi_button(_players_opt, Color.WHITE, 10, 4, false, false)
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
	JapaneseUiTheme.apply_urushi_button(_preset_opt, Color.WHITE, 10, 4, false, false)
	cfg_grid.add_child(_preset_opt)

	var rev_box := PanelContainer.new()
	rev_box.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.065, 0.11, 0.86), Color(0.68, 0.56, 0.34, 0.62), 6))
	rv.add_child(rev_box)
	_reveal_check = CheckBox.new()
	_reveal_check.text = "Открыть всю карту (без Тумана войны)"
	_reveal_check.add_theme_font_size_override("font_size", 13)
	_reveal_check.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	rev_box.add_child(_reveal_check)

	var mp_btn := Button.new()
	mp_btn.name = "MultiplayerLobbyButton"
	mp_btn.text = "⚔  Сетевая игра (Radmin VPN / LAN)"
	mp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_btn.custom_minimum_size = Vector2(0.0, 44.0)
	mp_btn.add_theme_font_size_override("font_size", 15)
	JapaneseUiTheme.apply_urushi_button(mp_btn, Color(0.88, 0.98, 1.12), 12, 6, false, true)
	mp_btn.pressed.connect(_open_multiplayer_lobby)
	rv.add_child(mp_btn)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	rv.add_child(action_row)

	var cfg_btn := Button.new()
	cfg_btn.text = "Настройки"
	cfg_btn.custom_minimum_size = Vector2(132.0, 56.0)
	cfg_btn.add_theme_font_size_override("font_size", 15)
	JapaneseUiTheme.apply_urushi_button(cfg_btn, Color.WHITE, 12, 6, false, true)
	cfg_btn.pressed.connect(func() -> void:
		_play_click()
		_settings_modal.open_modal()
	)
	action_row.add_child(cfg_btn)

	var launch_btn := Button.new()
	launch_btn.text = "В БОЙ · НАЧАТЬ ПОХОД"
	launch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch_btn.custom_minimum_size = Vector2(236.0, 56.0)
	launch_btn.add_theme_font_size_override("font_size", 19)
	JapaneseUiTheme.apply_hanko_button(launch_btn, 16, 8, Color.WHITE, true)
	launch_btn.pressed.connect(_on_launch_pressed)
	action_row.add_child(launch_btn)

	_settings_modal = SettingsModal.new(false)
	layer.add_child(_settings_modal)


func _play_intro_reveal() -> void:
	# Smooth staggered 0.45s reveal for header, left clan panel & right launch dock
	var panels := [
		{ "node": _header_panel, "delay": 0.04, "scale": Vector2(0.96, 0.96) },
		{ "node": _clan_panel,   "delay": 0.14, "scale": Vector2(0.95, 0.95) },
		{ "node": _right_panel,  "delay": 0.22, "scale": Vector2(0.95, 0.95) },
	]
	for item in panels:
		var p: PanelContainer = item["node"]
		if p == null:
			continue
		p.modulate.a = 0.0
		p.scale = item["scale"] as Vector2
		p.call_deferred("set", "pivot_offset", p.size * 0.5)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "modulate:a", 1.0, 0.42).set_delay(float(item["delay"])).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale", Vector2.ONE, 0.45).set_delay(float(item["delay"])).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh_selection_visuals() -> void:
	for cd in CLAN_DEFS:
		var ckey: String = str(cd["key"])
		var btn: Button = _clan_buttons[ckey]
		var is_sel := (ckey == _selected_civ)
		var col := Color.html(str(cd["color"]))
		if is_sel:
			# Active clan glows with imperial vermilion / tinted clan lacquer
			var clan_tint := col.lerp(Color.WHITE, 0.35)
			JapaneseUiTheme.apply_hanko_button(btn, 6, 6, clan_tint, true)
			_clan_unit_icon.texture = GameSettings.load_icon(str(cd["unit_icon"]))
			_clan_detail_lbl.text = "%s (%s)\nУникальный отряд: %s\n%s" % [
				str(cd["name"]), str(cd["kanji"]), str(cd["unique"]), str(cd["bonuses"])
			]
			# Live-tint the 3D Samurai guard's armor & clan banner in the sanctuary!
			for smat in _samurai_clan_mats:
				if is_instance_valid(smat):
					smat.set_shader_parameter("u_player_color", col)
			if _banner_mat != null:
				_banner_mat.albedo_color = col
		else:
			JapaneseUiTheme.apply_urushi_button(btn, Color(0.92, 0.90, 0.96, 0.96), 6, 6, false, true)

	for md in MODE_DEFS:
		var mid: String = str(md["id"])
		var mb: Button = _mode_buttons[mid]
		var is_sel := (mid == _selected_mode)
		if is_sel:
			var base_col: Color = md["col"]
			if mid == "skirmish":
				JapaneseUiTheme.apply_hanko_button(mb, 8, 6, Color.WHITE, true)
			else:
				JapaneseUiTheme.apply_urushi_button(mb, base_col.lerp(Color(1.0, 0.94, 0.78), 0.48), 8, 6, true, true)
		else:
			JapaneseUiTheme.apply_urushi_button(mb, Color(0.90, 0.88, 0.94, 0.95), 8, 6, false, true)


func _open_multiplayer_lobby() -> void:
	_play_click()
	if _mp_lobby == null:
		_mp_lobby = MULTIPLAYER_LOBBY_SCRIPT.new() as Control
		if _ui_layer != null:
			_ui_layer.add_child(_mp_lobby)
		else:
			add_child(_mp_lobby)
		if _mp_lobby.has_signal("match_started"):
			_mp_lobby.match_started.connect(_on_mp_match_started)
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
	# Keep the Main Menu shrine diorama crystal-clear so Mount Fuji, Dragon Kansai & Torii shine vividly!
	if _env != null:
		_env.volumetric_fog_enabled = false
		_env.fog_enabled = true
		_env.fog_density = 0.00065
		_env.fog_aerial_perspective = 0.12
		_env.glow_bloom = 0.06


func _panel_style(bg: Color, border: Color, pad: int = 10) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(pad)
	return st


func _mk_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	return l


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)
