extends CanvasLayer
class_name TutorialDirector

# =============================================================================
# Kami no Kuni: Sengoku Legends — Expanded Interactive Sengoku Tutorial (13 Lessons)
# - Bilingual RU / EN advisor scroll with high-contrast Objective Box & live checklists
# - Accurate packed-array PollSnapshot() detection (buildings, units, ages, quests, Torii)
# - Covers Economy, Ashigaru (Age I), 4-Age System & Heian Age-Up, Samurai (Age II),
#   Hero Altar & Kitsune/Oni Karma Paths, Formations, Combat, Celestial Brush,
#   Valley Side Quests & Neutral Villages, and Sacred Torii Victory!
# =============================================================================

var world: WorldController
var cam_input: RtsCameraInput
var hud: RtsHud

var _step_idx: int = 0
var _completed: bool = false
var _step_elapsed: float = 0.0
var _check_accum: float = 0.0
var _flash_timer: float = 0.0

# Tracking baselines
var _start_cam_pos: Vector3 = Vector3.ZERO
var _start_res_total: float = 0.0
var _start_ashigaru_count: int = 0
var _start_samurai_count: int = 0
var _start_spirit: float = 0.0
var _start_quest_count: int = 0
var _focus_world_pos: Vector3 = Vector3.ZERO
var _beacon_active: bool = false

# UI Nodes
var _card: PanelContainer
var _step_badge_lbl: Label
var _title_lbl: Label
var _body_lbl: Label
var _obj_panel: PanelContainer
var _obj_hdr_lbl: Label
var _obj_checklist_lbl: Label
var _controls_lbl: Label
var _reward_lbl: Label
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
		"body_ru": "Добро пожаловать, Даймё! Осмотрите долину вашего клана перед началом строительства.",
		"body_en": "Welcome, Daimyo! Survey your clan's valley before building your stronghold.",
		"ctrl_ru": "Клавиши: [WASD] / стрелки — движение · [Q]/[E] — поворот · Колесо — зум",
		"ctrl_en": "Controls: [WASD] / Arrows — Pan · [Q]/[E] — Rotate · Wheel — Zoom",
		"reward_ru": "",
		"reward_en": "",
	},
	{
		"id": "gather",
		"title_ru": "2. Экономика и добыча ресурсов",
		"title_en": "2. Economy & Resource Gathering",
		"body_ru": "В игре 4 ресурса: Дерево (здания), Рис (воины и эпохи), Золото (самураи и герои) и Камень (башни и замки).",
		"body_en": "There are 4 resources: Wood (buildings), Rice (units & ages), Gold (samurai & heroes), and Stone (towers & castles).",
		"ctrl_ru": "Как выполнить: выберите крестьянина [ЛКМ] или [.] → нажмите [ПКМ] на лес, ягоды или золотую жилу",
		"ctrl_en": "How to do it: Select a Villager [LMB] or [.] → [RMB] a tree, berry bush, or gold mine",
		"reward_ru": "Награда: +80 Дерева, +80 Риса",
		"reward_en": "Reward: +80 Wood, +80 Rice",
	},
	{
		"id": "house",
		"title_ru": "3. Дом Минка и лимит населения",
		"title_en": "3. Minka House & Population Cap",
		"body_ru": "Каждый «Дом минка» даёт +5 к лимиту населения. Без домов вы не сможете нанимать крестьян и воинов.",
		"body_en": "Each 'Minka House' adds +5 Population Cap. Without houses you cannot recruit new villagers or troops.",
		"ctrl_ru": "Как выполнить: выберите крестьянина → внизу нажмите «Дом минка» → поворот [Space] → [ЛКМ]",
		"ctrl_en": "How to do it: Select a Villager → click 'Minka House' at bottom → rotate [Space] → place [LMB]",
		"reward_ru": "Награда: +150 Дерева, +120 Риса",
		"reward_en": "Reward: +150 Wood, +120 Rice",
	},
	{
		"id": "dojo",
		"title_ru": "4. Постройка Додзё (I эпоха)",
		"title_en": "4. Build a Dojo (Age I)",
		"body_ru": "«Додзё» — главная казарма пехоты. В I эпохе (Яёй) в нём обучаются копейщики Асигару, а со II эпохи откроются Самураи.",
		"body_en": "The 'Dojo' is your infantry barracks. In Age I (Yayoi) it trains Ashigaru spearmen; Samurai unlock in Age II.",
		"ctrl_ru": "Как выполнить: выберите крестьянина → вкладка «Война» или панель стройки → «Додзё» → [ЛКМ]",
		"ctrl_en": "How to do it: Select a Villager → Military / Build bar → click 'Dojo' → place [LMB]",
		"reward_ru": "Награда: +140 Дерева, +200 Риса, +100 Золота",
		"reward_en": "Reward: +140 Wood, +200 Rice, +100 Gold",
	},
	{
		"id": "train_ashigaru",
		"title_ru": "5. Набор Асигару (войска I эпохи)",
		"title_en": "5. Train Ashigaru (Age I Infantry)",
		"body_ru": "Копейщики Асигару доступны уже в I эпохе и отлично останавливают кавалерию. Обучите первый отряд защиты.",
		"body_en": "Yari Ashigaru are available in Age I and excel against cavalry. Train your first vanguard squad.",
		"ctrl_ru": "Как выполнить: нажмите [ЛКМ] по Додзё → обучите 3 Асигару · Совет: [ПКМ] задаёт точку сбора",
		"ctrl_en": "How to do it: Click [LMB] your Dojo → train 3 Ashigaru · Tip: [RMB] sets the Rally Point",
		"reward_ru": "Награда: +350 Дерева, +850 Риса, +200 Золота (фонд II эпохи!)",
		"reward_en": "Reward: +350 Wood, +850 Rice, +200 Gold (Age II Advancement Grant!)",
	},
	{
		"id": "age_up",
		"title_ru": "6. Система эпох: переход во II эпоху (Хэйан)",
		"title_en": "6. The Age System: Advance to Age II (Heian)",
		"body_ru": "Клан развивается через 4 эпохи: I Яёй (база) → II Хэйан (Самураи, лучники, конница, Алтарь Героев) → III Камакура (Замок, синоби) → IV Сэнгоку (пушки Одзуцу).",
		"body_en": "Your clan advances across 4 Ages: I Yayoi (basics) → II Heian (Samurai, Archers, Cavalry, Hero Altar) → III Kamakura (Castle, Shinobi) → IV Sengoku (Dragon Cannons).",
		"ctrl_ru": "Как выполнить: наберите 10 населения (крестьяне в [H] или Асигару) → Главная усадьба [H] → «Эпоха Хэйан»",
		"ctrl_en": "How to do it: Reach 10 Population (Villagers at [H] or Ashigaru) → Town Center [H] → 'Heian Era'",
		"reward_ru": "Награда: +220 Дерева, +260 Риса, +220 Золота, +150 Камня",
		"reward_en": "Reward: +220 Wood, +260 Rice, +220 Gold, +150 Stone",
	},
	{
		"id": "train_samurai",
		"title_ru": "7. Элита II эпохи: найм Самураев",
		"title_en": "7. Age II Elite: Train Samurai",
		"body_ru": "В Эпохе Хэйан (II) открылись Самураи в Додзё, а также Стрельбище, Конюшня, Кузница, Рынок и Святилище!",
		"body_en": "Heian Era (Age II) unlocks Samurai at the Dojo, plus Archery, Stable, Forge, Market, and Shinto Shrine!",
		"ctrl_ru": "Как выполнить: выберите Додзё [ЛКМ] → наймите 2 Самураев (теперь кнопка разблокирована!)",
		"ctrl_en": "How to do it: Select your Dojo [LMB] → train 2 Samurai (now unlocked in Age II!)",
		"reward_ru": "Награда: +200 Дерева, +120 Золота, +150 Камня",
		"reward_en": "Reward: +200 Wood, +120 Gold, +150 Stone",
	},
	{
		"id": "hero_karma",
		"title_ru": "8. Алтарь Героев и пути Кицунэ / Они",
		"title_en": "8. Altar of Heroes & Kitsune / Oni Paths",
		"body_ru": "На «Алтаре Героев» (II эпоха) можно призвать легендарного Героя (Дзумамото, Широ или Онидзюцу, умения [1]–[4]). Молитвы и Святилища ведут по Пути Кицунэ (свет), а Казармы Демонов — по Пути Они (тьма).",
		"body_en": "The 'Altar of Heroes' (Age II) summons a Mythic Hero (Dzumamoto, Shiro, or Onijutsu, skills [1]–[4]). Prayers & Shrines follow Kitsune's light; Demon Barracks unlock Oni's dark legion.",
		"ctrl_ru": "Как выполнить: выберите крестьянина → вкладка «Духи / Мистика» → постройте «Алтарь Героев» (или «Святилище»)",
		"ctrl_en": "How to do it: Select a Villager → 'Spirit / Mystic' tab → build an 'Altar of Heroes' (or 'Shinto Shrine')",
		"reward_ru": "Награда: +200 Золота, +150 Риса, +80 Духа",
		"reward_en": "Reward: +200 Gold, +150 Rice, +80 Spirit",
	},
	{
		"id": "march",
		"title_ru": "9. Боевой строй и марш",
		"title_en": "9. Battle Formations & March",
		"body_ru": "Соберите отряд и выдвиньтесь к золотому маяку на дороге, где замечен вражеский дозор.",
		"body_en": "Rally your warriors and march toward the golden beacon on the road where enemy scouts were spotted.",
		"ctrl_ru": "Как выполнить: выделите армию рамкой [ЛКМ] (или [,]) → зажмите и протяните [ПКМ] у маяка для боевого строя",
		"ctrl_en": "How to do it: Box-select your army [LMB] (or [,]) → hold & drag [RMB] near the beacon to draw a battle line",
		"reward_ru": "",
		"reward_en": "",
	},
	{
		"id": "combat",
		"title_ru": "10. Первое сражение",
		"title_en": "10. First Skirmish",
		"body_ru": "Перед вами передовой дозор противника! Вступайте в бой и сокрушите разведчиков.",
		"body_en": "Enemy scouts block the valley road! Engage and defeat the enemy patrol.",
		"ctrl_ru": "Как выполнить: нажмите [ПКМ] по врагу (или [A] + [ЛКМ] — атака в движении)",
		"ctrl_en": "How to do it: [RMB] an enemy unit (or press [A] + [LMB] to Attack-Move)",
		"reward_ru": "Награда: полный запас Духа (+150), +100 всех ресурсов",
		"reward_en": "Reward: Full Spirit (+150), +100 All Resources",
	},
	{
		"id": "brush",
		"title_ru": "11. Кисть Аматэрасу (силы Духа)",
		"title_en": "11. Celestial Brush of Amaterasu",
		"body_ru": "Энергия Духа позволяет рисовать божественные чудеса прямо на карте: Цветение [5] лечит своих, Гроза [6] бьёт молнией, Вихрь [7] ускоряет, Рассвет [V] открывает карту.",
		"body_en": "Spirit energy lets you paint divine miracles on the map: Bloom [5] heals allies, Thunder [6] strikes foes, Gale [7] hastens, Dawn [V] reveals fog.",
		"ctrl_ru": "Как выполнить: выберите чудо на правой панели Кисти (клавиши [5], [6], [7] или [V]) и кликните [ЛКМ] на карте",
		"ctrl_en": "How to do it: Pick a miracle on the right Brush panel (keys [5], [6], [7], or [V]) and click [LMB] on the map",
		"reward_ru": "Награда: +100 Духа",
		"reward_en": "Reward: +100 Spirit",
	},
	{
		"id": "quests",
		"title_ru": "12. Побочные квесты, деревни и сокровища",
		"title_en": "12. Valley Side Quests & Neutral Villages",
		"body_ru": "Исследуя карту, вы открываете квесты («Пленница разбойников», «Племя Эдуя»), нейтральные лесопилки/шахты (дают +35% к добыче за помощь!) и сундуки со стражами-ёкаями.",
		"body_en": "Exploring the valley reveals story quests, neutral enterprises (+35% gather bonus when aided!), and Yokai-guarded treasure shrines.",
		"ctrl_ru": "Как выполнить: отправьте воина к золотому маяку ближайшего поселения/квеста — он появится в журнале квестов слева!",
		"ctrl_en": "How to do it: Send a warrior to the golden quest beacon — it will appear in your Quest Tracker on the left!",
		"reward_ru": "Награда: +150 Золота, +150 Риса",
		"reward_en": "Reward: +150 Gold, +150 Rice",
	},
	{
		"id": "torii",
		"title_ru": "13. Священные Тории и условия победы",
		"title_en": "13. Sacred Torii & Paths to Victory",
		"body_ru": "Победить в матче можно двумя путями: разгромить вражеские кланы ИЛИ захватить все 5 Священных Тории (Вознесение). Каждые Тории также приносят золото и Дух.",
		"body_en": "Win matches in two ways: defeat enemy clans OR claim all 5 Sacred Torii Gates (Sacred Ascension). Each held Torii also generates steady Gold & Spirit.",
		"ctrl_ru": "Как выполнить: подведите воинов к ближайшим Священным Тории (золотой маяк) и удерживайте их до захвата",
		"ctrl_en": "How to do it: March warriors to the nearest Sacred Torii Gate (golden beacon) and hold until captured",
		"reward_ru": "Финал обучения!",
		"reward_en": "Tutorial Finale!",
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

	# Clear, scannable Sensei Tutorial Card (top-center under resource bar, auto-height, never clips!)
	_card = PanelContainer.new()
	_card.name = "TutorialAdvisorCard"
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.0
	_card.anchor_bottom = 0.0
	_card.offset_left = -355.0
	_card.offset_right = 355.0
	_card.offset_top = 52.0
	_card.offset_bottom = 52.0
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(16, 12, Color(1.0, 1.0, 1.0, 0.97)))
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
	vb.add_theme_constant_override("separation", 6)
	hb.add_child(vb)

	# Top Title + Lesson Counter Pill
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vb.add_child(top_row)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(_title_lbl, 18, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	top_row.add_child(_title_lbl)

	var pill := PanelContainer.new()
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.46, 0.11, 0.09, 0.95)
	pill_sb.border_color = Color(0.95, 0.78, 0.34, 0.95)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(6)
	pill_sb.content_margin_left = 10
	pill_sb.content_margin_right = 10
	pill_sb.content_margin_top = 2
	pill_sb.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", pill_sb)
	top_row.add_child(pill)

	_step_badge_lbl = Label.new()
	JapaneseUiTheme.style_ui_bold_label(_step_badge_lbl, 12, Color(1.0, 0.94, 0.78))
	pill.add_child(_step_badge_lbl)

	# Concise Explanation Body
	_body_lbl = Label.new()
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_override("font", JapaneseUiTheme.get_ui_font())
	_body_lbl.add_theme_font_size_override("font_size", 13)
	_body_lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	vb.add_child(_body_lbl)

	# High-Contrast Objective Box (immediately tells the player WHAT to do & LIVE PROGRESS!)
	_obj_panel = PanelContainer.new()
	var obj_sb := StyleBoxFlat.new()
	obj_sb.bg_color = Color(0.06, 0.16, 0.12, 0.96)
	obj_sb.border_color = Color(0.36, 0.88, 0.56, 0.92)
	obj_sb.border_width_left = 4
	obj_sb.border_width_top = 1
	obj_sb.border_width_right = 1
	obj_sb.border_width_bottom = 1
	obj_sb.set_corner_radius_all(6)
	obj_sb.content_margin_left = 10
	obj_sb.content_margin_right = 10
	obj_sb.content_margin_top = 6
	obj_sb.content_margin_bottom = 6
	_obj_panel.add_theme_stylebox_override("panel", obj_sb)
	vb.add_child(_obj_panel)

	var obj_vb := VBoxContainer.new()
	obj_vb.add_theme_constant_override("separation", 3)
	_obj_panel.add_child(obj_vb)

	var obj_top := HBoxContainer.new()
	obj_top.add_theme_constant_override("separation", 8)
	obj_vb.add_child(obj_top)

	_obj_hdr_lbl = Label.new()
	JapaneseUiTheme.style_ui_bold_label(_obj_hdr_lbl, 12, Color(0.56, 0.98, 0.72))
	obj_top.add_child(_obj_hdr_lbl)

	_reward_lbl = Label.new()
	_reward_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	JapaneseUiTheme.style_ui_bold_label(_reward_lbl, 11, Color(0.98, 0.84, 0.42))
	obj_top.add_child(_reward_lbl)

	_obj_checklist_lbl = Label.new()
	_obj_checklist_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_ui_bold_label(_obj_checklist_lbl, 14, Color(0.94, 1.0, 0.95))
	obj_vb.add_child(_obj_checklist_lbl)

	_controls_lbl = Label.new()
	_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_lbl.add_theme_font_override("font", JapaneseUiTheme.get_ui_font())
	_controls_lbl.add_theme_font_size_override("font_size", 12)
	_controls_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.56))
	obj_vb.add_child(_controls_lbl)

	# Footer: Progress Bar + Focus Goal + Skip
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
	bg_sb.set_corner_radius_all(4)
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = Color(0.94, 0.76, 0.28, 1.0)
	fg_sb.set_corner_radius_all(4)
	_prog_bar.add_theme_stylebox_override("background", bg_sb)
	_prog_bar.add_theme_stylebox_override("fill", fg_sb)
	foot.add_child(_prog_bar)

	_focus_btn = Button.new()
	_focus_btn.focus_mode = Control.FOCUS_NONE
	_focus_btn.custom_minimum_size = Vector2(134.0, 28.0)
	_focus_btn.add_theme_font_size_override("font_size", 12)
	JapaneseUiTheme.apply_urushi_button(_focus_btn, Color(0.96, 0.80, 0.36), 8, 3, false, false)
	_focus_btn.pressed.connect(_on_focus_pressed)
	foot.add_child(_focus_btn)

	_skip_btn = Button.new()
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.custom_minimum_size = Vector2(114.0, 28.0)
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
	_victory_modal.offset_left = -330.0
	_victory_modal.offset_right = 330.0
	_victory_modal.offset_top = -205.0
	_victory_modal.offset_bottom = 205.0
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
	tor.inner_radius = 2.2
	tor.outer_radius = 2.75
	_beacon_ring.mesh = tor
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.86, 0.24, 0.94)
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.82, 0.20)
	rmat.emission_energy_multiplier = 2.4
	_beacon_ring.material_override = rmat
	_beacon_ring.position.y = 0.30
	_beacon_root.add_child(_beacon_ring)

	_beacon_pillar = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.40
	cyl.bottom_radius = 0.95
	cyl.height = 16.0
	_beacon_pillar.mesh = cyl
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = Color(1.0, 0.88, 0.36, 0.30)
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beacon_pillar.material_override = pmat
	_beacon_pillar.position.y = 8.0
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
	_start_ashigaru_count = _count_units_of_kind(snap, 0, 1) # UnitKind.Ashigaru == 1
	_start_samurai_count = _count_units_of_kind(snap, 0, 2)  # UnitKind.Samurai == 2
	_start_quest_count = _count_discovered_quests(snap)

	var sid: String = str(STEPS[_step_idx]["id"])
	match sid:
		"gather":
			_focus_world_pos = _find_nearest_resource(snap, base0)
			_beacon_active = true
		"house", "dojo", "hero_karma":
			_focus_world_pos = base0 + Vector3(8.5, 0.0, 7.5)
			_beacon_active = true
		"train_ashigaru", "train_samurai":
			var dojo_p := _find_building_pos(snap, 0, 6) # BuildingKind.Dojo == 6
			_focus_world_pos = dojo_p if dojo_p != Vector3.ZERO else base0
			_beacon_active = true
		"age_up":
			_focus_world_pos = base0
			_beacon_active = true
			# Ensure player has enough resources to focus on learning Ages rather than grinding
			if world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdTutorialGrantBonus"):
				var need_w := maxi(0, 320 - int(p0.get("wood", 0)))
				var need_f := maxi(0, 820 - int(p0.get("food", 0)))
				var need_g := maxi(0, 180 - int(p0.get("gold", 0)))
				if need_w > 0 or need_f > 0 or need_g > 0:
					world.sim_bridge.CmdTutorialGrantBonus(need_w, need_f, need_g, 0, 0.0)
		"march", "combat":
			if world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetTutorialScoutCampPos"):
				_focus_world_pos = world.sim_bridge.GetTutorialScoutCampPos()
			else:
				_focus_world_pos = base0 + Vector3(24.0, 0.0, 24.0)
			_beacon_active = true
		"brush":
			if world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdTutorialGrantBonus"):
				world.sim_bridge.CmdTutorialGrantBonus(0, 0, 0, 0, 150.0)
			var p0b := _get_p0(_get_snapshot())
			_start_spirit = maxf(100.0, float(p0b.get("spirit", 150.0)))
			_focus_world_pos = base0
		"quests":
			if world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetNearestTutorialQuestPos"):
				_focus_world_pos = world.sim_bridge.GetNearestTutorialQuestPos()
			else:
				_focus_world_pos = base0 + Vector3(36.0, 0.0, 14.0)
			_beacon_active = true
		"torii":
			_focus_world_pos = _find_nearest_torii(base0)
			_beacon_active = true

	if is_instance_valid(_beacon_root):
		_beacon_root.visible = _beacon_active
		if _beacon_active and world != null:
			var gy := world.sample_terrain_height(_focus_world_pos.x, _focus_world_pos.z)
			_beacon_root.position = Vector3(_focus_world_pos.x, gy, _focus_world_pos.z)

	_refresh_step_ui(snap)


func _refresh_step_ui(snap: Dictionary = {}) -> void:
	if not is_instance_valid(_card):
		return
	if snap.is_empty():
		snap = _get_snapshot()
	var en := Loc.is_en()
	if _step_idx < STEPS.size():
		var st: Dictionary = STEPS[_step_idx]
		_title_lbl.text = str(st["title_en"] if en else st["title_ru"])
		_step_badge_lbl.text = ("%s %d / %d" % ["LESSON" if en else "УРОК", _step_idx + 1, STEPS.size()])
		_body_lbl.text = str(st["body_en"] if en else st["body_ru"])
		_obj_hdr_lbl.text = "CURRENT OBJECTIVE" if en else "ТЕКУЩАЯ ЦЕЛЬ"
		_obj_checklist_lbl.text = _build_live_objective_text(str(st["id"]), snap, en)
		_controls_lbl.text = str(st["ctrl_en"] if en else st["ctrl_ru"])
		var rw: String = str(st["reward_en"] if en else st["reward_ru"])
		_reward_lbl.text = rw
		_reward_lbl.visible = not rw.is_empty()
		_prog_bar.value = float(_step_idx)
		_focus_btn.text = "Show Goal" if en else "Показать цель"
		_skip_btn.text = "Skip Step" if en else "Пропустить"
	if is_instance_valid(_victory_modal):
		var vb := _victory_modal.get_node("VictoryVB")
		(vb.get_node("VicTitle") as Label).text = "Tutorial Complete!" if en else "Обучение пройдено!"
		(vb.get_node("VicDesc") as Label).text = (
			"You have mastered all core systems of Kami no Kuni: Sengoku Legends!\n\n" +
			"Advance through all 4 Ages (Yayoi → Heian → Kamakura → Sengoku), complete valley quests for +35% bonuses, " +
			"walk Kitsune's light or Oni's dark path, command Mythic Heroes, and win by Conquest or all 5 Sacred Torii!"
		) if en else (
			"Вы освоили все ключевые механики Kami no Kuni: Sengoku Legends!\n\n" +
			"Развивайтесь через 4 эпохи (Яёй → Хэйан → Камакура → Сэнгоку), выполняйте квесты долины ради бонусов +35%, " +
			"выбирайте путь Кицунэ или Они, ведите в бой Героев и побеждайте разгромом врага или захватом 5 Тории!"
		)
		var btns := vb.get_child(vb.get_child_count() - 1)
		(btns.get_node("BtnNewBattle") as Button).text = "New Battle!" if en else "Новая битва!"
		(btns.get_node("BtnKeepPlaying") as Button).text = "Keep Playing" if en else "Продолжить"
		(btns.get_node("BtnMainMenu") as Button).text = "Main Menu" if en else "Главное меню"


func _build_live_objective_text(sid: String, snap: Dictionary, en: bool) -> String:
	var p0 := _get_p0(snap)
	match sid:
		"camera":
			var moved := 0.0
			if cam_input != null and cam_input.camera != null:
				moved = cam_input.camera.global_position.distance_to(_start_cam_pos)
			var pct := clampi(int(round((moved / 6.5) * 100.0)), 0, 100)
			return ("☐ Pan the camera across the valley (%d%%)" % pct) if en else ("☐ Сдвиньте камеру по долине (%d%%)" % pct)
		"gather":
			var cur_res := float(p0.get("wood", 0)) + float(p0.get("food", 0)) + float(p0.get("gold", 0)) + float(p0.get("stone", 0))
			var gained := maxi(0, int(round(cur_res - _start_res_total)))
			var gathering := _has_gathering_villager(snap, 0)
			var mark := "☑" if gathering else "☐"
			return ("%s Order a villager to gather resources (gathered: +%d / 15)" % [mark, gained]) if en else ("%s Отправьте крестьянина на добычу ресурсов (собрано: +%d / 15)" % [mark, gained])
		"house":
			var cnt := _count_buildings(snap, 0, 1)
			return ("☐ Place 1 Minka House (%d / 1)" % mini(cnt, 1)) if en else ("☐ Поставьте 1 Дом минка (%d / 1)" % mini(cnt, 1))
		"dojo":
			var cnt := _count_buildings(snap, 0, 6)
			return ("☐ Construct 1 Dojo (%d / 1)" % mini(cnt, 1)) if en else ("☐ Постройте 1 Додзё (%d / 1)" % mini(cnt, 1))
		"train_ashigaru":
			var trained := maxi(0, _count_units_of_kind(snap, 0, 1) - _start_ashigaru_count)
			return ("☐ Train 3 Yari Ashigaru at the Dojo (%d / 3)" % mini(trained, 3)) if en else ("☐ Обучите 3 Асигару в Додзё (%d / 3)" % mini(trained, 3))
		"age_up":
			var pop := int(p0.get("pop", 0))
			var age := int(p0.get("age", 1))
			var age_up := int(p0.get("age_up", 0))
			var m1 := "☑" if pop >= 10 else "☐"
			var m2 := "☑" if age >= 2 else "☐"
			if en:
				var line2 := "%s Advance to Age II (Heian Era) in Town Center [H]" % m2
				if age_up >= 2 and age < 2:
					line2 = "⏳ Advancing to Age II (Heian Era)..."
				return "%s Reach 10 Population (%d / 10)\n%s" % [m1, mini(pop, 10), line2]
			else:
				var line2 := "%s Нажмите «Эпоха Хэйан» в Главной усадьбе [H]" % m2
				if age_up >= 2 and age < 2:
					line2 = "⏳ Идёт переход во II эпоху (Хэйан)..."
				return "%s Наберите 10 населения (%d / 10)\n%s" % [m1, mini(pop, 10), line2]
		"train_samurai":
			var trained := maxi(0, _count_units_of_kind(snap, 0, 2) - _start_samurai_count)
			return ("☐ Train 2 Samurai at the Dojo (%d / 2)" % mini(trained, 2)) if en else ("☐ Обучите 2 Самураев в Додзё (%d / 2)" % mini(trained, 2))
		"hero_karma":
			var has_altar := _count_buildings(snap, 0, 16) >= 1
			var has_shrine := _count_buildings(snap, 0, 10) >= 1
			var done_c := 1 if (has_altar or has_shrine) else 0
			return ("☐ Build an Altar of Heroes or Shinto Shrine (%d / 1)" % done_c) if en else ("☐ Постройте Алтарь Героев или Святилище (%d / 1)" % done_c)
		"march":
			var near := _has_unit_near(snap, 0, _focus_world_pos, 13.0)
			return ("☐ March your warriors to the golden beacon (%s)" % ("Arrived!" if near else "In progress")) if en else ("☐ Подведите воинов к золотому маяку (%s)" % ("На месте!" if near else "В пути"))
		"combat":
			var rem := 3
			if world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetTutorialScoutsRemaining"):
				rem = clampi(int(world.sim_bridge.GetTutorialScoutsRemaining()), 0, 3)
			var defeated := 3 - rem
			return ("☐ Defeat the enemy scout patrol (%d / 3)" % defeated) if en else ("☐ Разбейте передовой дозор врага (%d / 3)" % defeated)
		"brush":
			var sp := int(round(float(p0.get("spirit", 0))))
			return ("☐ Cast any Celestial Brush miracle [5]/[6]/[7]/[V] (Spirit: %d)" % sp) if en else ("☐ Примените любое чудо Кисти Аматэрасу [5]/[6]/[7]/[V] (Дух: %d)" % sp)
		"quests":
			var near := _has_unit_near(snap, 0, _focus_world_pos, 18.0, true)
			var disc := _count_discovered_quests(snap) > _start_quest_count
			var done_c := 1 if (near or disc) else 0
			return ("☐ Send a unit to discover the nearest valley quest (%d / 1)" % done_c) if en else ("☐ Отправьте юнита открыть ближайший квест долины (%d / 1)" % done_c)
		"torii":
			var best_prog := _get_nearest_torii_progress(snap, 0)
			return ("☐ Capture the nearest Sacred Torii Gate (%d%%)" % best_prog) if en else ("☐ Захватите ближайшие Священные Тории (%d%%)" % best_prog)
	return ""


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
		match sid:
			"gather":
				world.sim_bridge.CmdTutorialGrantBonus(80, 80, 0, 0, 0.0)
			"house":
				world.sim_bridge.CmdTutorialGrantBonus(150, 120, 0, 0, 15.0)
			"dojo":
				world.sim_bridge.CmdTutorialGrantBonus(140, 200, 100, 0, 20.0)
			"train_ashigaru":
				world.sim_bridge.CmdTutorialGrantBonus(350, 850, 200, 0, 25.0)
			"age_up":
				world.sim_bridge.CmdTutorialGrantBonus(220, 260, 220, 150, 30.0)
			"train_samurai":
				world.sim_bridge.CmdTutorialGrantBonus(200, 0, 120, 150, 25.0)
			"hero_karma":
				world.sim_bridge.CmdTutorialGrantBonus(0, 150, 200, 0, 80.0)
			"combat":
				world.sim_bridge.CmdTutorialGrantBonus(100, 100, 100, 100, 150.0)
			"brush":
				world.sim_bridge.CmdTutorialGrantBonus(0, 0, 0, 0, 100.0)
			"quests":
				world.sim_bridge.CmdTutorialGrantBonus(0, 150, 150, 0, 25.0)
	_flash_timer = 0.45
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
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if is_instance_valid(_card):
			var g := _flash_timer / 0.45
			_card.modulate = Color(1.0 + g * 0.14, 1.0 + g * 0.22, 1.0 + g * 0.10, 1.0)
	elif is_instance_valid(_card):
		_card.modulate = Color.WHITE

	if _beacon_active and is_instance_valid(_beacon_ring):
		_beacon_ring.rotation.y += delta * 1.6
		var sc := 1.0 + 0.14 * sin(_step_elapsed * 4.2)
		_beacon_ring.scale = Vector3(sc, 1.0, sc)

	_check_accum += delta
	if _check_accum < 0.22:
		return
	_check_accum = 0.0

	var sid: String = str(STEPS[_step_idx]["id"])
	var snap := _get_snapshot()
	if snap.is_empty():
		return

	# Live-refresh checklist counters!
	if is_instance_valid(_obj_checklist_lbl):
		_obj_checklist_lbl.text = _build_live_objective_text(sid, snap, Loc.is_en())

	var done := false
	match sid:
		"camera":
			if cam_input != null and cam_input.camera != null:
				if cam_input.camera.global_position.distance_to(_start_cam_pos) >= 6.5:
					done = true
		"gather":
			var p0 := _get_p0(snap)
			var cur_res := float(p0.get("wood", 0)) + float(p0.get("food", 0)) + float(p0.get("gold", 0)) + float(p0.get("stone", 0))
			if cur_res >= _start_res_total + 15.0 or (_has_gathering_villager(snap, 0) and _step_elapsed >= 1.2):
				done = true
		"house":
			if _count_buildings(snap, 0, 1) >= 1: # BuildingKind.House == 1
				done = true
		"dojo":
			if _count_buildings(snap, 0, 6) >= 1: # BuildingKind.Dojo == 6
				done = true
		"train_ashigaru":
			if _count_units_of_kind(snap, 0, 1) >= _start_ashigaru_count + 3: # UnitKind.Ashigaru == 1
				done = true
		"age_up":
			var p0 := _get_p0(snap)
			if int(p0.get("age", 1)) >= 2:
				done = true
		"train_samurai":
			if _count_units_of_kind(snap, 0, 2) >= _start_samurai_count + 2: # UnitKind.Samurai == 2
				done = true
		"hero_karma":
			# Complete when player places Altar of Heroes (16) OR Shinto Shrine (10)
			if _count_buildings(snap, 0, 16) >= 1 or _count_buildings(snap, 0, 10) >= 1:
				done = true
		"march":
			if _has_unit_near(snap, 0, _focus_world_pos, 13.0):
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
			if any_cd or cur_sp <= _start_spirit - 20.0:
				done = true
		"quests":
			if _has_unit_near(snap, 0, _focus_world_pos, 18.0, true) or _count_discovered_quests(snap) > _start_quest_count:
				done = true
		"torii":
			var sites: Array = snap.get("sacred_sites", [])
			for s in sites:
				if s is Dictionary and int(s.get("owner", -1)) == 0:
					done = true
					break

	if done:
		_advance_step()


# =============================================================================
# Packed-Array PollSnapshot() Helpers (100% synced with SimBridge.cs!)
# =============================================================================

func _get_p0(snap: Dictionary) -> Dictionary:
	var players: Array = snap.get("players", [])
	return players[0] if players.size() > 0 and players[0] is Dictionary else {}


func _count_buildings(snap: Dictionary, team: int, bkind: int) -> int:
	var teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("bldg_hp", PackedFloat32Array())
	var n := mini(teams.size(), mini(kinds.size(), hps.size()))
	var cnt := 0
	for i in range(n):
		if int(teams[i]) == team and int(kinds[i]) == bkind and float(hps[i]) > 0.0:
			cnt += 1
	return cnt


func _find_building_pos(snap: Dictionary, team: int, bkind: int) -> Vector3:
	var teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("bldg_hp", PackedFloat32Array())
	var positions: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var n := mini(teams.size(), mini(kinds.size(), mini(hps.size(), positions.size())))
	for i in range(n):
		if int(teams[i]) == team and int(kinds[i]) == bkind and float(hps[i]) > 0.0:
			return positions[i]
	return Vector3.ZERO


func _count_units_of_kind(snap: Dictionary, team: int, ukind: int) -> int:
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var n := mini(teams.size(), mini(kinds.size(), hps.size()))
	var cnt := 0
	for i in range(n):
		if int(teams[i]) == team and int(kinds[i]) == ukind and float(hps[i]) > 0.0:
			cnt += 1
	return cnt


func _has_gathering_villager(snap: Dictionary, team: int) -> bool:
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var orders: PackedInt32Array = snap.get("unit_orders", PackedInt32Array())
	var n := mini(teams.size(), mini(kinds.size(), mini(hps.size(), orders.size())))
	for i in range(n):
		if int(teams[i]) == team and int(kinds[i]) == 0 and float(hps[i]) > 0.0:
			var ord := int(orders[i])
			# OrderKind.Gather == 3, OrderKind.ReturnResource == 4
			if ord == 3 or ord == 4:
				return true
	return false


func _has_unit_near(snap: Dictionary, team: int, pos: Vector3, rad: float, include_villagers: bool = false) -> bool:
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var positions: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var n := mini(teams.size(), mini(kinds.size(), mini(hps.size(), positions.size())))
	for i in range(n):
		if int(teams[i]) == team and float(hps[i]) > 0.0:
			if not include_villagers and int(kinds[i]) == 0:
				continue
			var p: Vector3 = positions[i]
			if Vector2(p.x - pos.x, p.z - pos.z).length() <= rad:
				return true
	return false


func _find_nearest_resource(snap: Dictionary, origin: Vector3) -> Vector3:
	var best := origin + Vector3(10.0, 0.0, 6.0)
	var best_d := 99999.0
	var positions: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
	var amounts: PackedFloat32Array = snap.get("res_amounts", PackedFloat32Array())
	var n := mini(positions.size(), amounts.size())
	for i in range(n):
		if float(amounts[i]) > 10.0:
			var p: Vector3 = positions[i]
			var d := Vector2(p.x - origin.x, p.z - origin.z).length()
			if d > 5.0 and d < best_d:
				best_d = d
				best = Vector3(p.x, 0.0, p.z)
	return best


func _count_discovered_quests(snap: Dictionary) -> int:
	var cnt := 0
	var ents: Array = snap.get("enterprises", [])
	cnt += ents.size()
	if world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetQuestLog"):
		var qlog: Array = world.sim_bridge.GetQuestLog()
		cnt = maxi(cnt, qlog.size())
	return cnt


func _get_nearest_torii_progress(snap: Dictionary, team: int) -> int:
	var sites: Array = snap.get("sacred_sites", [])
	var best_pct := 0
	for s in sites:
		if s is Dictionary:
			if int(s.get("owner", -1)) == team:
				return 100
			var ct: int = int(s.get("capturing_team", -1))
			if ct == team:
				var p := clampi(int(round(float(s.get("capture_progress", 0.0)) * 100.0)), 0, 100)
				best_pct = maxi(best_pct, p)
	return best_pct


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
