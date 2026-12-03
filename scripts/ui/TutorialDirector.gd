extends CanvasLayer
class_name TutorialDirector

# =============================================================================
# Kami no Kuni: Sengoku Legends — Interactive Guided Sengoku Tutorial (9 Steps)
# Bilingual RU / EN advisor scroll + 3D pulsing golden beacon + live detection!
# =============================================================================

var world: WorldController
var cam_input: RtsCameraInput
var hud: RtsHud

var _step_idx: int = 0
var _completed: bool = false
var _step_elapsed: float = 0.0
var _check_accum: float = 0.0

# Tracking baselines
var _start_cam_pos: Vector3 = Vector3.ZERO
var _start_res_total: float = 0.0
var _start_mil_count: int = 0
var _start_spirit: float = 0.0
var _focus_world_pos: Vector3 = Vector3.ZERO
var _beacon_active: bool = false

# UI Nodes
var _card: PanelContainer
var _step_badge_lbl: Label
var _title_lbl: Label
var _body_lbl: Label
var _hint_lbl: Label
var _prog_bar: ProgressBar
var _focus_btn: Button
var _skip_btn: Button
var _victory_modal: PanelContainer

# 3D Golden Objective Beacon
var _beacon_root: Node3D
var _beacon_ring: MeshInstance3D
var _beacon_pillar: MeshInstance3D

const STEPS := [
	{
		"id": "camera",
		"title_ru": "1. Управление камерой",
		"title_en": "1. Camera Controls",
		"body_ru": "Добро пожаловать, Даймё! Осмотрите долину вашего клана.\nДвигайте камеру клавишами [WASD] (или стрелками), вращайте [Q]/[E] и приближайте колёсиком мыши.",
		"body_en": "Welcome, Daimyo! Survey your clan's valley.\nPan the camera with [WASD] (or arrow keys), rotate with [Q]/[E], and zoom with the mouse wheel.",
		"hint_ru": "Цель: сдвиньте камеру по долине",
		"hint_en": "Goal: Pan the camera across the valley",
	},
	{
		"id": "gather",
		"title_ru": "2. Добыча ресурсов",
		"title_en": "2. Gather Resources",
		"body_ru": "Экономика — опора клана. Выберите крестьянина [ЛКМ] (или клавишей [.]) и отправьте его [ПКМ] на ближайший лес, ягоды или золотую жилу.",
		"body_en": "Economy is the backbone of your clan. Select a Villager [LMB] (or press [.]) and [RMB] a nearby tree, berry bush, or gold mine.",
		"hint_ru": "Цель: назначьте крестьянина на добычу ресурсов",
		"hint_en": "Goal: Order a villager to gather resources",
	},
	{
		"id": "house",
		"title_ru": "3. Строительство дома Минка",
		"title_en": "3. Build a Minka House",
		"body_ru": "Чтобы нанимать больше воинов, нужен лимит населения.\nВыберите крестьянина, нажмите на «Минка (Дом)» в нижней панели, поверните [Space] и поставьте [ЛКМ].",
		"body_en": "To raise a larger army, expand your population cap.\nSelect a Villager, click 'Minka House' on the bottom bar, rotate with [Space], and place with [LMB].",
		"hint_ru": "Цель: начните или завершите постройку 1 дома Минка (Награда: +120 Дерева, +100 Риса)",
		"hint_en": "Goal: Place 1 Minka House (Reward: +120 Wood, +100 Rice)",
	},
	{
		"id": "dojo",
		"title_ru": "4. Постройка Додзё",
		"title_en": "4. Construct a Samurai Dojo",
		"body_ru": "Враги не дремлют! Поручите крестьянину построить «Додзё» — здесь обучаются копейщики Асигару и благородные Самураи.",
		"body_en": "Enemies stir across the valley! Have a Villager construct a 'Samurai Dojo' to train Ashigaru spearmen and noble Samurai.",
		"hint_ru": "Цель: постройте Додзё (Награда: +150 Риса, +150 Золота)",
		"hint_en": "Goal: Build a Samurai Dojo (Reward: +150 Rice, +150 Gold)",
	},
	{
		"id": "train",
		"title_ru": "5. Набор воинов клана",
		"title_en": "5. Train Clan Warriors",
		"body_ru": "Нажмите [ЛКМ] по вашему Додзё и обучите 3 воинов (Асигару или Самураев).\nСовет: [ПКМ] по земле при выбранном здании задаёт точку сбора!",
		"body_en": "Click [LMB] on your Dojo and train 3 warriors (Ashigaru or Samurai).\nTip: [RMB] ground while a building is selected to set its Rally Point!",
		"hint_ru": "Цель: обучите 3 новых воинов в Додзё",
		"hint_en": "Goal: Train 3 new warriors at the Dojo",
	},
	{
		"id": "march",
		"title_ru": "6. Боевой строй и марш",
		"title_en": "6. Formations & March",
		"body_ru": "Выделите армию рамкой [ЛКМ] (или клавишей [,]) и отправьте к золотому маяку [ПКМ].\nЗажмите и протяните [ПКМ], чтобы выстроить воинов в боевую линию!",
		"body_en": "Box-select your warriors [LMB] (or press [,]) and march to the golden beacon [RMB].\nHold and drag [RMB] to draw a custom battle line!",
		"hint_ru": "Цель: подведите воинов к золотому маяку разведчиков",
		"hint_en": "Goal: March your warriors to the golden beacon",
	},
	{
		"id": "combat",
		"title_ru": "7. Первое сражение",
		"title_en": "7. First Skirmish",
		"body_ru": "Перед вами передовой дозор противника! Прикажите воинам атаковать врагов [ПКМ] (или нажмите [A] + [ЛКМ] для атаки в движении).",
		"body_en": "Enemy scouts block the road ahead! Order your warriors to attack [RMB] (or press [A] + [LMB] to Attack-Move).",
		"hint_ru": "Цель: разбейте 3 вражеских разведчиков (Награда: полный запас Духа)",
		"hint_en": "Goal: Defeat the 3 enemy scouts (Reward: Full Spirit)",
	},
	{
		"id": "brush",
		"title_ru": "8. Кисть Аматэрасу",
		"title_en": "8. Celestial Brush of Amaterasu",
		"body_ru": "Овладейте силой богов! Выберите «Цветение» [5] (лечение союзников) или «Гроза» [6] на правой панели Кисти Аматэрасу и примените [ЛКМ] на поле боя.",
		"body_en": "Wield divine power! Select 'Bloom' [5] (heals allies) or 'Thunder' [6] on the right Celestial Brush panel and cast [LMB] on the battlefield.",
		"hint_ru": "Цель: примените любую силу Кисти Аматэрасу",
		"hint_en": "Goal: Cast any Celestial Brush power",
	},
	{
		"id": "torii",
		"title_ru": "9. Священные Тории",
		"title_en": "9. Capture Sacred Torii",
		"body_ru": "Священные Тории дают постоянный приток золота и Духа, а захват всех 5 Тории открывает путь к победе Вознесения!\nПодведите воинов к ближайшим Тории, чтобы захватить их.",
		"body_en": "Sacred Torii Gates grant steady Gold & Spirit — capturing all 5 triggers Sacred Ascension victory!\nMarch your warriors to the nearest Torii Gate to claim it.",
		"hint_ru": "Цель: захватите ближайшие Священные Тории",
		"hint_en": "Goal: Capture the nearest Sacred Torii Gate",
	},
]


func setup(p_world: WorldController, p_cam_input: RtsCameraInput, p_hud: RtsHud) -> void:
	world = p_world
	cam_input = p_cam_input
	hud = p_hud
	layer = 28
	_build_ui()
	_build_3d_beacon()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("language_changed"):
		gs.language_changed.connect(func(_l: String) -> void: _refresh_step_ui())
	_enter_step(0)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Floating Sensei Tutorial Card (top-center under resource bar, never blocks play!)
	_card = PanelContainer.new()
	_card.name = "TutorialAdvisorCard"
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.0
	_card.anchor_bottom = 0.0
	_card.offset_left = -310.0
	_card.offset_right = 310.0
	_card.offset_top = 56.0
	_card.offset_bottom = 224.0
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(18, 12, Color(1.0, 1.0, 1.0, 0.96)))
	root.add_child(_card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_card.add_child(hb)

	# Daimyo Sensei Portrait Badge
	var gs_icon := get_node_or_null("/root/GameSettings")
	var tex: Texture2D = gs_icon.load_icon("icons/unit_daimyo.png") if (gs_icon != null and gs_icon.has_method("load_icon")) else null
	var badge_dict := JapaneseUiTheme.make_woodblock_portrait(tex, 64.0, 56.0, JapaneseUiTheme.COL_GOLD_BRIGHT, true, false)
	var badge_frame: Control = badge_dict["frame"] as Control
	badge_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(badge_frame)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	hb.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vb.add_child(top_row)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(_title_lbl, 18, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	top_row.add_child(_title_lbl)

	_step_badge_lbl = Label.new()
	JapaneseUiTheme.style_ui_bold_label(_step_badge_lbl, 13, Color(0.95, 0.86, 0.64))
	top_row.add_child(_step_badge_lbl)

	_body_lbl = Label.new()
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_override("font", JapaneseUiTheme.get_ui_font())
	_body_lbl.add_theme_font_size_override("font_size", 13)
	_body_lbl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.86))
	vb.add_child(_body_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_ui_bold_label(_hint_lbl, 13, Color(0.55, 0.95, 0.68))
	vb.add_child(_hint_lbl)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	vb.add_child(foot)

	_prog_bar = ProgressBar.new()
	_prog_bar.min_value = 0.0
	_prog_bar.max_value = float(STEPS.size())
	_prog_bar.show_percentage = false
	_prog_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_prog_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prog_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.14, 0.11, 0.16, 0.9)
	bg_sb.corner_radius_top_left = 4
	bg_sb.corner_radius_top_right = 4
	bg_sb.corner_radius_bottom_left = 4
	bg_sb.corner_radius_bottom_right = 4
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = Color(0.94, 0.76, 0.28, 1.0)
	fg_sb.corner_radius_top_left = 4
	fg_sb.corner_radius_top_right = 4
	fg_sb.corner_radius_bottom_left = 4
	fg_sb.corner_radius_bottom_right = 4
	_prog_bar.add_theme_stylebox_override("background", bg_sb)
	_prog_bar.add_theme_stylebox_override("fill", fg_sb)
	foot.add_child(_prog_bar)

	_focus_btn = Button.new()
	_focus_btn.focus_mode = Control.FOCUS_NONE
	_focus_btn.custom_minimum_size = Vector2(126.0, 28.0)
	_focus_btn.add_theme_font_size_override("font_size", 12)
	JapaneseUiTheme.apply_urushi_button(_focus_btn, Color(0.96, 0.80, 0.36), 8, 3, false, false)
	_focus_btn.pressed.connect(_on_focus_pressed)
	foot.add_child(_focus_btn)

	_skip_btn = Button.new()
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.custom_minimum_size = Vector2(108.0, 28.0)
	_skip_btn.add_theme_font_size_override("font_size", 12)
	JapaneseUiTheme.apply_urushi_button(_skip_btn, Color(0.72, 0.68, 0.64), 8, 3, false, false)
	_skip_btn.pressed.connect(_advance_step)
	foot.add_child(_skip_btn)

	_build_victory_modal(root)


func _build_victory_modal(parent: Control) -> void:
	_victory_modal = PanelContainer.new()
	_victory_modal.visible = false
	_victory_modal.anchor_left = 0.5
	_victory_modal.anchor_right = 0.5
	_victory_modal.anchor_top = 0.5
	_victory_modal.anchor_bottom = 0.5
	_victory_modal.offset_left = -310.0
	_victory_modal.offset_right = 310.0
	_victory_modal.offset_top = -195.0
	_victory_modal.offset_bottom = 195.0
	_victory_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_victory_modal.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(28, 22, Color(1.0, 1.0, 1.0, 0.98)))
	parent.add_child(_victory_modal)

	var vb := VBoxContainer.new()
	vb.name = "VictoryVB"
	vb.add_theme_constant_override("separation", 12)
	_victory_modal.add_child(vb)

	var ttl := Label.new()
	ttl.name = "VicTitle"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_display_label(ttl, 28, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	vb.add_child(ttl)

	vb.add_child(JapaneseUiTheme.make_brush_divider(8.0, Color(1.0, 0.88, 0.50, 0.85)))

	var desc := Label.new()
	desc.name = "VicDesc"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_override("font", JapaneseUiTheme.get_ui_font())
	desc.add_theme_font_size_override("font_size", 15)
	desc.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84))
	vb.add_child(desc)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	vb.add_child(btns)

	var b_new := Button.new()
	b_new.name = "BtnNewBattle"
	b_new.focus_mode = Control.FOCUS_NONE
	b_new.custom_minimum_size = Vector2(175.0, 44.0)
	JapaneseUiTheme.apply_urushi_button(b_new, Color(0.95, 0.74, 0.26), 12, 8, true, false)
	b_new.pressed.connect(func() -> void:
		var gs := get_node_or_null("/root/GameSettings")
		if gs != null:
			gs.mode = "skirmish"
			gs.difficulty = "normal"
			gs.player_count = 2
			gs.reveal_map = false
		get_tree().change_scene_to_file("res://scenes/main_battlefield.tscn")
	)
	btns.add_child(b_new)

	var b_cont := Button.new()
	b_cont.name = "BtnKeepPlaying"
	b_cont.focus_mode = Control.FOCUS_NONE
	b_cont.custom_minimum_size = Vector2(155.0, 44.0)
	JapaneseUiTheme.apply_urushi_button(b_cont, Color(0.78, 0.74, 0.66), 10, 8, false, false)
	b_cont.pressed.connect(func() -> void:
		_victory_modal.visible = false
		_card.visible = false
	)
	btns.add_child(b_cont)

	var b_menu := Button.new()
	b_menu.name = "BtnMainMenu"
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.custom_minimum_size = Vector2(155.0, 44.0)
	JapaneseUiTheme.apply_urushi_button(b_menu, Color(0.84, 0.34, 0.28), 10, 8, false, false)
	b_menu.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	btns.add_child(b_menu)


func _build_3d_beacon() -> void:
	if world == null:
		return
	_beacon_root = Node3D.new()
	_beacon_root.name = "TutorialObjectiveBeacon"
	_beacon_root.visible = false
	world.add_child(_beacon_root)

	_beacon_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 2.1
	tor.outer_radius = 2.55
	_beacon_ring.mesh = tor
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.84, 0.26, 0.90)
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.80, 0.20)
	rmat.emission_energy_multiplier = 2.2
	_beacon_ring.material_override = rmat
	_beacon_ring.position.y = 0.25
	_beacon_root.add_child(_beacon_ring)

	_beacon_pillar = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.85
	cyl.height = 14.0
	_beacon_pillar.mesh = cyl
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(1.0, 0.88, 0.36, 0.26)
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beacon_pillar.material_override = pmat
	_beacon_pillar.position.y = 7.0
	_beacon_root.add_child(_beacon_pillar)


func _get_snapshot() -> Dictionary:
	if world != null and world.sim_bridge != null:
		return world.sim_bridge.PollSnapshot()
	return {}


func _enter_step(idx: int) -> void:
	if idx >= STEPS.size():
		_finish_tutorial()
		return
	_step_idx = idx
	_step_elapsed = 0.0
	_beacon_active = false

	var snap := _get_snapshot()
	var base0: Vector3 = world.sim_bridge.GetBasePosition(0) if (world != null and world.sim_bridge != null) else Vector3.ZERO
	_focus_world_pos = base0

	if cam_input != null and cam_input.camera != null:
		_start_cam_pos = cam_input.camera.global_position

	var p0 := _get_p0(snap)
	_start_res_total = float(p0.get("wood", 0)) + float(p0.get("food", 0)) + float(p0.get("gold", 0)) + float(p0.get("stone", 0))
	_start_spirit = float(p0.get("spirit", 0))
	_start_mil_count = _count_military(snap, 0)

	var sid: String = str(STEPS[_step_idx]["id"])
	if sid == "gather":
		_focus_world_pos = _find_nearest_resource(snap, base0)
		_beacon_active = true
	elif sid == "house" or sid == "dojo":
		_focus_world_pos = base0 + Vector3(8.0, 0.0, 7.0)
		_beacon_active = true
	elif sid == "march" or sid == "combat":
		if world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetTutorialScoutCampPos"):
			_focus_world_pos = world.sim_bridge.GetTutorialScoutCampPos()
		else:
			_focus_world_pos = base0 + Vector3(24.0, 0.0, 24.0)
		_beacon_active = true
	elif sid == "brush":
		if world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdTutorialGrantBonus"):
			world.sim_bridge.CmdTutorialGrantBonus(0, 0, 0, 0, 150.0)
		var p0b := _get_p0(_get_snapshot())
		_start_spirit = maxf(100.0, float(p0b.get("spirit", 150.0)))
		_focus_world_pos = base0
	elif sid == "torii":
		_focus_world_pos = _find_nearest_torii(base0)
		_beacon_active = true

	if is_instance_valid(_beacon_root):
		_beacon_root.visible = _beacon_active
		if _beacon_active and world != null:
			var gy := world.sample_terrain_height(_focus_world_pos.x, _focus_world_pos.z)
			_beacon_root.position = Vector3(_focus_world_pos.x, gy, _focus_world_pos.z)

	_refresh_step_ui()


func _refresh_step_ui() -> void:
	if not is_instance_valid(_card):
		return
	var en := Loc.is_en()
	if _step_idx < STEPS.size():
		var st: Dictionary = STEPS[_step_idx]
		_title_lbl.text = str(st["title_en"] if en else st["title_ru"])
		_step_badge_lbl.text = ("%s %d / %d" % ["Lesson" if en else "Урок", _step_idx + 1, STEPS.size()])
		_body_lbl.text = str(st["body_en"] if en else st["body_ru"])
		_hint_lbl.text = "▸ " + str(st["hint_en"] if en else st["hint_ru"])
		_prog_bar.value = float(_step_idx)
		_focus_btn.text = "Focus Goal" if en else "Показать цель"
		_skip_btn.text = "Skip Step" if en else "Пропустить"
	if is_instance_valid(_victory_modal):
		var vb := _victory_modal.get_node("VictoryVB")
		(vb.get_node("VicTitle") as Label).text = "Tutorial Complete!" if en else "Обучение пройдено!"
		(vb.get_node("VicDesc") as Label).text = (
			"You have mastered the essentials of Kami no Kuni: Sengoku Legends!\n\n" +
			"In full battles, build Shrines for Kitsune's light or Demon Barracks for Oni's legion, " +
			"summon Mythic Heroes at the Hero Altar, and claim all 5 Sacred Torii Gates or conquer enemy castles!"
		) if en else (
			"Вы освоили основы управления в Kami no Kuni: Sengoku Legends!\n\n" +
			"В полноценной битве стройте Святилища ради силы Кицунэ или Казармы Демонов ради легиона Они, " +
			"призывайте легендарных Героев на Алтаре и побеждайте через 5 Священных Тории или разгром врага!"
		)
		var btns := vb.get_child(vb.get_child_count() - 1)
		(btns.get_node("BtnNewBattle") as Button).text = "New Battle!" if en else "Новая битва!"
		(btns.get_node("BtnKeepPlaying") as Button).text = "Keep Playing" if en else "Продолжить"
		(btns.get_node("BtnMainMenu") as Button).text = "Main Menu" if en else "Главное меню"


func _on_focus_pressed() -> void:
	if cam_input != null and cam_input.has_method("focus_world_position"):
		cam_input.focus_world_position(_focus_world_pos)
	elif cam_input != null and cam_input.get("target") != null:
		cam_input.set("target", Vector3(_focus_world_pos.x, 0.0, _focus_world_pos.z))


func _advance_step() -> void:
	if _completed:
		return
	var sid: String = str(STEPS[_step_idx]["id"])
	if world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdTutorialGrantBonus"):
		if sid == "house":
			world.sim_bridge.CmdTutorialGrantBonus(120, 100, 0, 0, 20.0)
		elif sid == "dojo":
			world.sim_bridge.CmdTutorialGrantBonus(0, 150, 150, 0, 25.0)
		elif sid == "combat":
			world.sim_bridge.CmdTutorialGrantBonus(100, 100, 100, 50, 150.0)
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("koto_chime" if _step_idx < STEPS.size() - 1 else "horagai_ascension", -3.0, 0.04, 100)
	_enter_step(_step_idx + 1)


func _finish_tutorial() -> void:
	_completed = true
	_prog_bar.value = float(STEPS.size())
	if is_instance_valid(_beacon_root):
		_beacon_root.visible = false
	_refresh_step_ui()
	_card.visible = false
	_victory_modal.visible = true
	JapaneseUiTheme.reveal_modal_centered(_victory_modal, 0.24)


func _process(delta: float) -> void:
	if _completed or world == null or world.sim_bridge == null:
		return
	_step_elapsed += delta
	if _beacon_active and is_instance_valid(_beacon_ring):
		_beacon_ring.rotation.y += delta * 1.4
		var sc := 1.0 + 0.12 * sin(_step_elapsed * 4.0)
		_beacon_ring.scale = Vector3(sc, 1.0, sc)

	_check_accum += delta
	if _check_accum < 0.22:
		return
	_check_accum = 0.0

	var sid: String = str(STEPS[_step_idx]["id"])
	var snap := _get_snapshot()
	if snap.is_empty():
		return

	var done := false
	match sid:
		"camera":
			if cam_input != null and cam_input.camera != null:
				if cam_input.camera.global_position.distance_to(_start_cam_pos) >= 6.5:
					done = true
		"gather":
			var p0 := _get_p0(snap)
			var cur_res := float(p0.get("wood", 0)) + float(p0.get("food", 0)) + float(p0.get("gold", 0)) + float(p0.get("stone", 0))
			if cur_res >= _start_res_total + 15.0 or _has_gathering_villager(snap, 0):
				done = _step_elapsed >= 1.2
		"house":
			if _count_buildings(snap, 0, 1) >= 1: # BuildingKind.House == 1
				done = true
		"dojo":
			if _count_buildings(snap, 0, 6) >= 1: # BuildingKind.Dojo == 6
				done = true
		"train":
			if _count_military(snap, 0) >= _start_mil_count + 3:
				done = true
		"march":
			if _has_unit_near(snap, 0, _focus_world_pos, 11.5):
				done = true
		"combat":
			if world.sim_bridge.has_method("GetTutorialScoutsRemaining"):
				if int(world.sim_bridge.GetTutorialScoutsRemaining()) <= 0:
					done = true
		"brush":
			var p0b := _get_p0(snap)
			var cur_sp := float(p0b.get("spirit", _start_spirit))
			var cds: Array = p0b.get("brush_cooldowns", [])
			var any_cd := false
			for cd in cds:
				if float(cd) > 0.5:
					any_cd = true
					break
			if any_cd or cur_sp <= _start_spirit - 25.0:
				done = true
		"torii":
			var sites: Array = snap.get("sacred_sites", [])
			for s in sites:
				if s is Dictionary and int(s.get("owner", -1)) == 0:
					done = true
					break

	if done:
		_advance_step()


func _get_p0(snap: Dictionary) -> Dictionary:
	var players: Array = snap.get("players", [])
	return players[0] if players.size() > 0 and players[0] is Dictionary else {}


func _count_buildings(snap: Dictionary, team: int, bkind: int) -> int:
	var n := 0
	for b in snap.get("buildings", []):
		if b is Dictionary and int(b.get("team", -1)) == team and int(b.get("kind", -1)) == bkind and float(b.get("hp", 0)) > 0.0:
			n += 1
	return n


func _count_military(snap: Dictionary, team: int) -> int:
	var n := 0
	for u in snap.get("units", []):
		if u is Dictionary and int(u.get("team", -1)) == team and int(u.get("kind", 0)) != 0 and float(u.get("hp", 0)) > 0.0:
			n += 1
	return n


func _has_gathering_villager(snap: Dictionary, team: int) -> bool:
	for u in snap.get("units", []):
		if u is Dictionary and int(u.get("team", -1)) == team and int(u.get("kind", -1)) == 0:
			var ord: int = int(u.get("order", 0))
			if ord == 4 or ord == 5 or float(u.get("carry", 0)) > 0.5: # Gather / Return / Carrying
				return true
	return false


func _has_unit_near(snap: Dictionary, team: int, pos: Vector3, rad: float) -> bool:
	for u in snap.get("units", []):
		if u is Dictionary and int(u.get("team", -1)) == team and int(u.get("kind", 0)) != 0 and float(u.get("hp", 0)) > 0.0:
			if Vector2(float(u.get("x", 0)) - pos.x, float(u.get("z", 0)) - pos.z).length() <= rad:
				return true
	return false


func _find_nearest_resource(snap: Dictionary, origin: Vector3) -> Vector3:
	var best := origin + Vector3(10.0, 0.0, 6.0)
	var best_d := 99999.0
	for r in snap.get("resources", []):
		if r is Dictionary and float(r.get("amount", 0)) > 10.0:
			var rx := float(r.get("x", 0))
			var rz := float(r.get("z", 0))
			var d := Vector2(rx - origin.x, rz - origin.z).length()
			if d > 5.0 and d < best_d:
				best_d = d
				best = Vector3(rx, 0.0, rz)
	return best


func _find_nearest_torii(origin: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var best_d := 99999.0
	if world != null and world.sim_bridge != null:
		for s in world.sim_bridge.GetToriiSpots():
			if s is Dictionary:
				var sx := float(s.get("x", 0))
				var sz := float(s.get("z", 0))
				var d := Vector2(sx - origin.x, sz - origin.z).length()
				if d < best_d:
					best_d = d
					best = Vector3(sx, 0.0, sz)
	return best
