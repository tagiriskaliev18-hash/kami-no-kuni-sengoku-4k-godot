extends CanvasLayer
class_name RtsHud

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — 4K Ukiyo-e Washi Scroll RTS HUD
# Top Resource/Era Bar, Left Vertical Kitsune/Oni Karma Bar, Top-Center
# Celestial Brush Bar, Bottom-Left Minimap, Bottom-Center Selection + Dota-Style
# Hero 4-Skill Bar, Bottom-Right Context Command Card, [F3] Telemetry & Victory.
# =============================================================================

const AGE_META := {
	1: { "roman": "I",   "name": "Яёй",      "kanji": "弥生", "icon": "icons/age_feudal.png" },
	2: { "roman": "II",  "name": "Хэйан",    "kanji": "平安", "icon": "icons/age_heian.png" },
	3: { "roman": "III", "name": "Камакура", "kanji": "鎌倉", "icon": "icons/age_kamakura.png" },
	4: { "roman": "IV",  "name": "Сэнгоку",  "kanji": "戦国", "icon": "icons/age_sengoku.png" },
}

var world: WorldController
var cam_input: RtsCameraInput

var _root: Control
var _minimap: MinimapView
var _settings_modal: SettingsModal

# Top bar labels
var _lbl_wood: Label
var _lbl_food: Label
var _lbl_gold: Label
var _lbl_stone: Label
var _lbl_pop: Label
var _lbl_spirit: Label
var _lbl_era: Label
var _era_icon: TextureRect
var _lbl_timer: Label
var _btn_speed: Button
var _btn_time: Button
var _speed_idx: int = 0
const SPEEDS := [1.0, 1.5, 2.0]

# Karma bar widgets
var _karma_fill_top: ColorRect
var _karma_fill_bot: ColorRect
var _karma_val_lbl: Label
var _karma_tier_lbl: Label

# Brush buttons
var _brush_btns: Array[Button] = []
var _brush_cd_lbls: Array[Label] = []

# Bottom-center Selection & Hero 4-skill bar
var _sel_portrait: TextureRect
var _sel_name_lbl: Label
var _sel_stats_lbl: Label
var _sel_hp_bar: ProgressBar
var _sel_queue_bar: ProgressBar
var _sel_queue_lbl: Label
var _sel_multi_grid: GridContainer
var _hero_skill_box: VBoxContainer
var _hero_meta_lbl: Label
var _hero_mana_bar: ProgressBar
var _hero_skill_btns: Array[Button] = []
var _hero_skill_cd_lbls: Array[Label] = []
var _active_hero_id: int = -1

# Bottom-right Command Card
var _cmd_title: Label
var _cmd_grid: GridContainer
var _cmd_signature: String = ""

# Telemetry & Banners
var _perf_panel: PanelContainer
var _perf_lbl: Label
var _mode_banner: PanelContainer
var _mode_lbl: Label
var _quest_banner: PanelContainer
var _quest_lbl: Label
var _victory_overlay: Control
var _victory_title: Label
var _victory_stats: Label

var _ui_accum: float = 0.0
var _hud_visible: bool = true
var _perf_visible: bool = true
var _paused_by_modal: bool = false


func setup(p_world: WorldController, p_cam: RtsCameraInput) -> void:
	world = p_world
	cam_input = p_cam
	layer = 10

	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_washi_bar()
	_build_brush_bar()
	_build_left_karma_bar()
	_build_bottom_minimap()
	_build_bottom_selection_panel()
	_build_bottom_command_card()
	_build_telemetry_panel()
	_build_mode_and_quest_banners()
	_build_victory_overlay()

	_settings_modal = SettingsModal.new(true)
	_settings_modal.closed.connect(_on_settings_closed)
	_settings_modal.return_to_menu_requested.connect(_on_return_to_menu)
	_settings_modal.restart_requested.connect(_on_restart_match)
	_settings_modal.reveal_map_toggled.connect(_on_reveal_toggled)
	add_child(_settings_modal)

	world.selection_changed.connect(_on_selection_changed)
	world.time_phase_changed.connect(_on_time_phase_changed)
	if not world.get_time_phase_name().is_empty():
		_on_time_phase_changed(world.get_time_phase_name())
	cam_input.mode_changed.connect(_on_mode_changed)
	cam_input.pause_requested.connect(toggle_pause_modal)
	cam_input.toggle_hud_requested.connect(_toggle_hud_visibility)
	cam_input.toggle_perf_requested.connect(_toggle_perf_visibility)

	_refresh_selection_and_commands(true)


func _process(delta: float) -> void:
	if world == null:
		return
	_ui_accum += delta
	if _ui_accum < 0.14:
		return
	_ui_accum = 0.0
	_refresh_hud_live()


# =============================================================================
# 1. Washi Scroll Style Helpers
# =============================================================================

func _make_washi_style(bg: Color = Color(0.10, 0.08, 0.13, 0.90), border: Color = Color(0.86, 0.68, 0.30, 0.92), radius: int = 6) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(radius)
	st.set_content_margin_all(8)
	return st


func _make_icon_rect(icon_path: String, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tex := GameSettings.load_icon(icon_path)
	if tex != null:
		tr.texture = tex
	return tr


func _make_hud_btn(label: String, icon_path: String = "", min_sz: Vector2 = Vector2(58, 52), accent: Color = Color(0.18, 0.14, 0.22)) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = min_sz
	b.clip_text = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = true
	if not icon_path.is_empty():
		var tex := GameSettings.load_icon(icon_path)
		if tex != null:
			b.icon = tex
	var st := _make_washi_style(accent, Color(0.82, 0.65, 0.28, 0.85), 5)
	st.set_content_margin_all(4)
	b.add_theme_stylebox_override("normal", st)
	var hov := st.duplicate() as StyleBoxFlat
	hov.bg_color = accent.lightened(0.16)
	hov.border_color = Color(1.0, 0.88, 0.44)
	b.add_theme_stylebox_override("hover", hov)
	var dis := st.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.10, 0.09, 0.12, 0.72)
	dis.border_color = Color(0.38, 0.34, 0.34, 0.55)
	b.add_theme_stylebox_override("disabled", dis)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	return b


# =============================================================================
# 2. Top Washi Bar, Celestial Brush Bar & Left Vertical Karma Bar
# =============================================================================

func _build_top_washi_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, 48)
	bar.add_theme_stylebox_override("panel", _make_washi_style(Color(0.09, 0.07, 0.12, 0.92), Color(0.86, 0.68, 0.28, 0.92), 0))
	_root.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	bar.add_child(hbox)

	# Resources with PNG icons
	_lbl_wood = _add_res_chip(hbox, "icons/tech_bamboo_forestry.png", "Дерево", Color(0.68, 0.90, 0.52))
	_lbl_food = _add_res_chip(hbox, "icons/tech_rice_harvest.png", "Рис", Color(1.0, 0.86, 0.48))
	_lbl_gold = _add_res_chip(hbox, "icons/tech_market_koban.png", "Золото", Color(1.0, 0.80, 0.24))
	_lbl_stone = _add_res_chip(hbox, "icons/tech_stone_base.png", "Камень", Color(0.78, 0.84, 0.94))
	_lbl_pop = _add_res_chip(hbox, "icons/bldg_jp_house.png", "Люди", Color(0.96, 0.92, 0.84))
	_lbl_spirit = _add_res_chip(hbox, "icons/tech_shinto_blessing.png", "Дух", Color(0.56, 0.94, 0.96))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Era Badge
	var era_box := HBoxContainer.new()
	era_box.add_theme_constant_override("separation", 6)
	_era_icon = _make_icon_rect("icons/age_feudal.png", Vector2(28, 28))
	era_box.add_child(_era_icon)
	_lbl_era = Label.new()
	_lbl_era.text = "I · 弥生 Яёй"
	_lbl_era.add_theme_font_size_override("font_size", 15)
	_lbl_era.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	era_box.add_child(_lbl_era)
	hbox.add_child(era_box)

	_lbl_timer = Label.new()
	_lbl_timer.text = "00:00"
	_lbl_timer.add_theme_font_size_override("font_size", 15)
	_lbl_timer.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	hbox.add_child(_lbl_timer)

	_btn_speed = _make_hud_btn("1.0x", "", Vector2(54, 30), Color(0.20, 0.17, 0.28))
	_btn_speed.pressed.connect(_cycle_speed)
	hbox.add_child(_btn_speed)

	_btn_time = _make_hud_btn("День [T]", "", Vector2(124, 30), Color(0.22, 0.16, 0.26))
	_btn_time.pressed.connect(func() -> void: world.cycle_time_of_day())
	hbox.add_child(_btn_time)

	var perf_btn := _make_hud_btn("FPS [F3]", "", Vector2(76, 30), Color(0.16, 0.22, 0.28))
	perf_btn.pressed.connect(_toggle_perf_visibility)
	hbox.add_child(perf_btn)

	var pause_btn := _make_hud_btn("Меню [Esc]", "", Vector2(96, 30), Color(0.58, 0.18, 0.16))
	pause_btn.pressed.connect(toggle_pause_modal)
	hbox.add_child(pause_btn)


func _add_res_chip(parent: Control, icon_path: String, tooltip: String, col: Color) -> Label:
	var hb := HBoxContainer.new()
	hb.tooltip_text = tooltip
	hb.add_theme_constant_override("separation", 5)
	hb.add_child(_make_icon_rect(icon_path, Vector2(24, 24)))
	var lbl := Label.new()
	lbl.text = "0"
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", col)
	hb.add_child(lbl)
	parent.add_child(hb)
	return lbl


func _build_brush_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.position = Vector2(-175, 54)
	panel.custom_minimum_size = Vector2(350, 62)
	panel.add_theme_stylebox_override("panel", _make_washi_style(Color(0.09, 0.07, 0.13, 0.88), Color(0.92, 0.72, 0.32, 0.90), 8))
	_root.add_child(panel)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	panel.add_child(hb)

	var defs := [
		{ "key": "bloom",   "label": "[1] Цветение (40)", "icon": "icons/brush_bloom.png",   "col": Color(0.45, 0.16, 0.28) },
		{ "key": "thunder", "label": "[2] Молния (65)",   "icon": "icons/brush_thunder.png", "col": Color(0.22, 0.28, 0.44) },
		{ "key": "gale",    "label": "[3] Вихрь (50)",    "icon": "icons/brush_gale.png",    "col": Color(0.14, 0.36, 0.34) },
	]
	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var btn := _make_hud_btn(str(d["label"]), str(d["icon"]), Vector2(106, 48), d["col"])
		var bkey: String = str(d["key"])
		btn.pressed.connect(func() -> void: cam_input.start_brush_mode(bkey))
		box.add_child(btn)
		var cd := Label.new()
		cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd.add_theme_font_size_override("font_size", 11)
		cd.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
		box.add_child(cd)
		hb.add_child(box)
		_brush_btns.append(btn)
		_brush_cd_lbls.append(cd)


func _build_left_karma_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.position = Vector2(12, -165)
	panel.custom_minimum_size = Vector2(68, 310)
	panel.add_theme_stylebox_override("panel", _make_washi_style(Color(0.08, 0.07, 0.12, 0.88), Color(0.86, 0.68, 0.30, 0.90), 8))
	_root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 5)
	panel.add_child(vb)

	var kitsune_ic := _make_icon_rect("icons/yokai_kitsune.png", Vector2(38, 38))
	kitsune_ic.tooltip_text = "Путь Кицунэ (+500): Свет, гармония и благословение Ками"
	vb.add_child(kitsune_ic)

	var track := Control.new()
	track.custom_minimum_size = Vector2(22, 168)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(track)

	var bg := ColorRect.new()
	bg.color = Color(0.14, 0.12, 0.18, 0.95)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track.add_child(bg)

	_karma_fill_top = ColorRect.new()
	_karma_fill_top.color = Color(1.0, 0.82, 0.28, 0.95)
	_karma_fill_top.position = Vector2(3, 84)
	_karma_fill_top.size = Vector2(16, 0)
	track.add_child(_karma_fill_top)

	_karma_fill_bot = ColorRect.new()
	_karma_fill_bot.color = Color(0.88, 0.14, 0.18, 0.95)
	_karma_fill_bot.position = Vector2(3, 84)
	_karma_fill_bot.size = Vector2(16, 0)
	track.add_child(_karma_fill_bot)

	var mid := ColorRect.new()
	mid.color = Color(1.0, 0.96, 0.86, 0.85)
	mid.position = Vector2(0, 83)
	mid.size = Vector2(22, 2)
	track.add_child(mid)

	var oni_ic := _make_icon_rect("icons/yokai_oni.png", Vector2(38, 38))
	oni_ic.tooltip_text = "Путь Они (-500): При -200 открываются Казармы Демонов!"
	vb.add_child(oni_ic)

	_karma_val_lbl = Label.new()
	_karma_val_lbl.text = "0"
	_karma_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_karma_val_lbl.add_theme_font_size_override("font_size", 13)
	_karma_val_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.78))
	vb.add_child(_karma_val_lbl)

	_karma_tier_lbl = Label.new()
	_karma_tier_lbl.text = "Баланс"
	_karma_tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_karma_tier_lbl.add_theme_font_size_override("font_size", 10)
	_karma_tier_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 0.66))
	vb.add_child(_karma_tier_lbl)


# =============================================================================
# 3. Bottom Bar: Minimap + Selection/Hero-Skills + Context Command Card
# =============================================================================

func _build_bottom_minimap() -> void:
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	frame.position = Vector2(12, -252)
	frame.custom_minimum_size = Vector2(244, 240)
	frame.add_theme_stylebox_override("panel", _make_washi_style(Color(0.08, 0.06, 0.11, 0.94), Color(0.88, 0.70, 0.30, 0.95), 6))
	_root.add_child(frame)

	_minimap = MinimapView.new()
	_minimap.setup(world, cam_input)
	frame.add_child(_minimap)


func _build_bottom_selection_panel() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 268
	panel.offset_right = -430
	panel.offset_top = -212
	panel.offset_bottom = -10
	panel.add_theme_stylebox_override("panel", _make_washi_style(Color(0.09, 0.07, 0.12, 0.92), Color(0.84, 0.68, 0.30, 0.92), 8))
	_root.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	panel.add_child(hbox)

	# Portrait + Stats column
	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(215, 0)
	left_v.add_theme_constant_override("separation", 6)
	hbox.add_child(left_v)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 10)
	left_v.add_child(top_r)

	_sel_portrait = _make_icon_rect("icons/civ_oda.png", Vector2(68, 68))
	top_r.add_child(_sel_portrait)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_r.add_child(info_v)

	_sel_name_lbl = Label.new()
	_sel_name_lbl.text = "Выберите отряд или постройку"
	_sel_name_lbl.add_theme_font_size_override("font_size", 15)
	_sel_name_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	info_v.add_child(_sel_name_lbl)

	_sel_stats_lbl = Label.new()
	_sel_stats_lbl.text = "ЛКМ: выбор · ПКМ: приказ · [1/2/3]: Кисть"
	_sel_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_stats_lbl.add_theme_font_size_override("font_size", 12)
	_sel_stats_lbl.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))
	info_v.add_child(_sel_stats_lbl)

	_sel_hp_bar = ProgressBar.new()
	_sel_hp_bar.custom_minimum_size = Vector2(0, 18)
	_sel_hp_bar.visible = false
	left_v.add_child(_sel_hp_bar)

	_sel_queue_lbl = Label.new()
	_sel_queue_lbl.visible = false
	_sel_queue_lbl.add_theme_font_size_override("font_size", 12)
	_sel_queue_lbl.add_theme_color_override("font_color", Color(0.75, 0.90, 1.0))
	left_v.add_child(_sel_queue_lbl)

	_sel_queue_bar = ProgressBar.new()
	_sel_queue_bar.custom_minimum_size = Vector2(0, 14)
	_sel_queue_bar.visible = false
	left_v.add_child(_sel_queue_bar)

	# Right side: Multi-selection grid OR Dota-Style Hero 4-Skill Bar
	var right_stack := VBoxContainer.new()
	right_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(right_stack)

	_sel_multi_grid = GridContainer.new()
	_sel_multi_grid.columns = 9
	_sel_multi_grid.add_theme_constant_override("h_separation", 4)
	_sel_multi_grid.add_theme_constant_override("v_separation", 4)
	right_stack.add_child(_sel_multi_grid)

	_hero_skill_box = VBoxContainer.new()
	_hero_skill_box.visible = false
	_hero_skill_box.add_theme_constant_override("separation", 6)
	right_stack.add_child(_hero_skill_box)

	var htop := HBoxContainer.new()
	_hero_meta_lbl = Label.new()
	_hero_meta_lbl.text = "Ур. 1 · Мана"
	_hero_meta_lbl.add_theme_font_size_override("font_size", 13)
	_hero_meta_lbl.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
	htop.add_child(_hero_meta_lbl)
	_hero_mana_bar = ProgressBar.new()
	_hero_mana_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_mana_bar.custom_minimum_size = Vector2(180, 18)
	htop.add_child(_hero_mana_bar)
	_hero_skill_box.add_child(htop)

	var skill_row := HBoxContainer.new()
	skill_row.add_theme_constant_override("separation", 8)
	_hero_skill_box.add_child(skill_row)

	for si in range(4):
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 2)
		var sb := _make_hud_btn("Скилл %d" % (si + 1), "", Vector2(92, 68), Color(0.24, 0.14, 0.18) if si == 3 else Color(0.16, 0.16, 0.26))
		var slot := si
		sb.pressed.connect(func() -> void:
			if _active_hero_id >= 0:
				cam_input.start_hero_skill(_active_hero_id, slot)
		)
		sv.add_child(sb)
		var scd := Label.new()
		scd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		scd.add_theme_font_size_override("font_size", 11)
		scd.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
		sv.add_child(scd)
		skill_row.add_child(sv)
		_hero_skill_btns.append(sb)
		_hero_skill_cd_lbls.append(scd)


func _build_bottom_command_card() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.position = Vector2(-418, -252)
	panel.custom_minimum_size = Vector2(406, 240)
	panel.add_theme_stylebox_override("panel", _make_washi_style(Color(0.09, 0.07, 0.12, 0.94), Color(0.88, 0.70, 0.30, 0.95), 8))
	_root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	_cmd_title = Label.new()
	_cmd_title.text = "КОМАНДЫ КЛАНА"
	_cmd_title.add_theme_font_size_override("font_size", 13)
	_cmd_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.50))
	vb.add_child(_cmd_title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_cmd_grid = GridContainer.new()
	_cmd_grid.columns = 5
	_cmd_grid.add_theme_constant_override("h_separation", 5)
	_cmd_grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_cmd_grid)


func _build_telemetry_panel() -> void:
	_perf_panel = PanelContainer.new()
	_perf_panel.position = Vector2(14, 58)
	_perf_panel.add_theme_stylebox_override("panel", _make_washi_style(Color(0.06, 0.05, 0.09, 0.82), Color(0.84, 0.68, 0.30, 0.78), 6))
	_root.add_child(_perf_panel)

	_perf_lbl = Label.new()
	_perf_lbl.add_theme_font_size_override("font_size", 12)
	_perf_lbl.add_theme_color_override("font_color", Color(0.95, 0.93, 0.84))
	_perf_panel.add_child(_perf_lbl)


func _build_mode_and_quest_banners() -> void:
	_mode_banner = PanelContainer.new()
	_mode_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mode_banner.position = Vector2(-190, 124)
	_mode_banner.custom_minimum_size = Vector2(380, 34)
	_mode_banner.visible = false
	_mode_banner.add_theme_stylebox_override("panel", _make_washi_style(Color(0.46, 0.14, 0.12, 0.92), Color(1.0, 0.84, 0.38)))
	_root.add_child(_mode_banner)

	_mode_lbl = Label.new()
	_mode_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_lbl.add_theme_font_size_override("font_size", 14)
	_mode_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.84))
	_mode_banner.add_child(_mode_lbl)

	_quest_banner = PanelContainer.new()
	_quest_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_banner.position = Vector2(-340, 58)
	_quest_banner.custom_minimum_size = Vector2(326, 0)
	_quest_banner.visible = false
	_quest_banner.add_theme_stylebox_override("panel", _make_washi_style(Color(0.12, 0.10, 0.16, 0.90), Color(0.95, 0.76, 0.32)))
	_root.add_child(_quest_banner)

	_quest_lbl = Label.new()
	_quest_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_lbl.add_theme_font_size_override("font_size", 12)
	_quest_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.80))
	_quest_banner.add_child(_quest_lbl)


func _build_victory_overlay() -> void:
	_victory_overlay = Control.new()
	_victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.visible = false
	add_child(_victory_overlay)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.03, 0.08, 0.78)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 260)
	card.add_theme_stylebox_override("panel", _make_washi_style(Color(0.11, 0.08, 0.14, 0.96), Color(1.0, 0.82, 0.34), 10))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16)
	card.add_child(vb)

	_victory_title = Label.new()
	_victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_title.add_theme_font_size_override("font_size", 34)
	_victory_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.38))
	vb.add_child(_victory_title)

	_victory_stats = Label.new()
	_victory_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_stats.add_theme_font_size_override("font_size", 16)
	_victory_stats.add_theme_color_override("font_color", Color(0.95, 0.90, 0.82))
	vb.add_child(_victory_stats)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	vb.add_child(row)

	var rematch := _make_hud_btn("Реванш", "", Vector2(150, 44), Color(0.20, 0.50, 0.30))
	rematch.pressed.connect(_on_restart_match)
	row.add_child(rematch)

	var back := _make_hud_btn("В Главное Меню", "", Vector2(165, 44), Color(0.66, 0.18, 0.16))
	back.pressed.connect(_on_return_to_menu)
	row.add_child(back)


# =============================================================================
# 4. Live Refresh (Resources, Karma, Brush, Hero Skills, Telemetry, Victory)
# =============================================================================

func _refresh_hud_live() -> void:
	var snap: Dictionary = world.latest_snapshot
	if snap.is_empty():
		return
	var lp := world.get_local_player_dict()
	if not lp.is_empty():
		_lbl_wood.text = str(int(lp.get("wood", 0)))
		_lbl_food.text = str(int(lp.get("food", 0)))
		_lbl_gold.text = str(int(lp.get("gold", 0)))
		_lbl_stone.text = str(int(lp.get("stone", 0)))
		_lbl_pop.text = "%d/%d" % [int(lp.get("pop", 0)), int(lp.get("pop_cap", 0))]
		_lbl_spirit.text = "%d/%d" % [int(lp.get("spirit", 0)), int(lp.get("max_spirit", 150))]

		var age: int = clampi(int(lp.get("age", 1)), 1, 4)
		var am: Dictionary = AGE_META[age]
		_lbl_era.text = "%s · %s %s" % [am["roman"], am["kanji"], am["name"]]
		var etex := GameSettings.load_icon(str(am["icon"]))
		if etex != null:
			_era_icon.texture = etex

		# Vertical Karma Bar (+500 Kitsune / -500 Oni)
		var align: float = clampf(float(lp.get("alignment", 0.0)), -500.0, 500.0)
		_karma_val_lbl.text = "%+d" % int(round(align))
		if align >= 0.0:
			var h := (align / 500.0) * 82.0
			_karma_fill_top.position = Vector2(3, 84.0 - h)
			_karma_fill_top.size = Vector2(16, h)
			_karma_fill_bot.size = Vector2(16, 0)
			_karma_tier_lbl.text = "Кицунэ" if align >= 100.0 else "Баланс"
		else:
			var h := (-align / 500.0) * 82.0
			_karma_fill_top.size = Vector2(16, 0)
			_karma_fill_bot.position = Vector2(3, 84.0)
			_karma_fill_bot.size = Vector2(16, h)
			_karma_tier_lbl.text = "Они ★" if align <= -200.0 else "Тень"

		# Celestial Brush cooldowns & spirit affordability
		var spirit: float = float(lp.get("spirit", 0.0))
		var cds := [float(lp.get("bloom_cd", 0.0)), float(lp.get("thunder_cd", 0.0)), float(lp.get("gale_cd", 0.0))]
		var costs := [40.0, 65.0, 50.0]
		for i in range(3):
			var cd_v: float = cds[i]
			_brush_btns[i].disabled = cd_v > 0.1 or spirit < costs[i]
			_brush_cd_lbls[i].text = ("КД %.0fс" % cd_v) if cd_v > 0.1 else "Готово"

		# Victory / Defeat Check
		var winner: int = int(snap.get("winner", -1))
		if winner >= 0 and not _victory_overlay.visible:
			_victory_overlay.visible = true
			var won := (winner == world.local_team)
			_victory_title.text = "ПОБЕДА КЛАНА · 勝利!" if won else "ПОРАЖЕНИЕ · 敗北"
			_victory_stats.text = "Повержено врагов: %d  |  Потери: %d  |  Время: %s" % [
				int(lp.get("kills", 0)), int(lp.get("losses", 0)), _lbl_timer.text
			]

	# Timer
	var elapsed: float = float(snap.get("elapsed", 0.0))
	var mins := int(elapsed) / 60
	var secs := int(elapsed) % 60
	_lbl_timer.text = "%02d:%02d" % [mins, secs]

	# Quest / Dialog toast
	var dtitle: String = str(snap.get("dialog_title", ""))
	var dtext: String = str(snap.get("dialog_text", ""))
	if not dtitle.is_empty():
		_quest_banner.visible = true
		_quest_lbl.text = "%s\n%s" % [dtitle, dtext]
	else:
		_quest_banner.visible = false

	# Live Selection HP / Building Queue / Hero Mana & Cooldowns
	_refresh_selection_and_commands(false)

	# Telemetry [F3]
	if _perf_visible and _perf_panel.visible:
		var vp := get_viewport()
		var vp_rid := vp.get_viewport_rid()
		var fps := Performance.get_monitor(Performance.TIME_FPS)
		var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		var sim_ms := float(snap.get("sim_ms", 0.0))
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
		var vp_sz := vp.get_visible_rect().size
		var gs := get_node_or_null("/root/GameSettings")
		var pname: String = str(gs.get_preset_spec()["name"]) if gs != null else "High"
		_perf_lbl.text = (
			"FPS: %.0f | GPU: %.2f ms | CPU: %.2f ms | Sim: %.2f ms\n" +
			"Draw Calls: %d | Prims: %d | VRAM: %.0f MB\n" +
			"Юниты: %d | Здания: %d | Ресурсы: %d\n" +
			"%dx%d · %s"
		) % [
			fps, gpu_ms, cpu_ms, sim_ms, dc, prims, vram,
			int(snap.get("unit_count", 0)), int(snap.get("building_count", 0)), int(snap.get("resource_count", 0)),
			int(vp_sz.x), int(vp_sz.y), pname
		]


func _on_selection_changed(_u: PackedInt32Array, _b: int) -> void:
	_refresh_selection_and_commands(true)


func _refresh_selection_and_commands(force_rebuild_cmds: bool) -> void:
	var uids := world.selected_unit_ids
	var bid := world.selected_building_id
	_active_hero_id = -1

	if uids.size() == 1:
		var uid := uids[0]
		var rec := world.get_unit_record(uid)
		if not rec.is_empty():
			var kind: int = int(rec.get("kind", 0))
			var meta: Dictionary = world.units_meta[kind] if kind < world.units_meta.size() else {}
			_sel_portrait.texture = GameSettings.load_icon(str(meta.get("icon_path", "icons/unit_samurai.png")))
			_sel_name_lbl.text = str(meta.get("name", "Воин"))
			var hp: float = float(rec.get("hp", 0.0))
			var max_hp: float = maxf(1.0, float(rec.get("max_hp", 1.0)))
			_sel_stats_lbl.text = "HP: %d/%d | Атк: %.0f | Брн: %.0f/%.0f | Дал: %.1f" % [
				int(hp), int(max_hp), float(meta.get("attack", 0)), float(meta.get("melee_armor", 0)), float(meta.get("pierce_armor", 0)), float(meta.get("range", 1))
			]
			_sel_hp_bar.visible = true
			_sel_hp_bar.max_value = max_hp
			_sel_hp_bar.value = hp
			_sel_queue_bar.visible = false
			_sel_queue_lbl.visible = false
			_sel_multi_grid.visible = false

			# Check if Altar Hero -> show Dota-style 4-Skill Bar
			if bool(meta.get("is_hero", false)) and int(rec.get("team", -1)) == world.local_team:
				_active_hero_id = uid
				_hero_skill_box.visible = true
				_update_hero_skill_bar(uid, meta)
			else:
				_hero_skill_box.visible = false

			_rebuild_command_card_if_needed("unit_%d_%d" % [kind, int(rec.get("team", -1))], force_rebuild_cmds)
			return

	elif uids.size() > 1:
		_sel_hp_bar.visible = false
		_sel_queue_bar.visible = false
		_sel_queue_lbl.visible = false
		_hero_skill_box.visible = false
		_sel_multi_grid.visible = true
		_sel_name_lbl.text = "Выбрано отрядов: %d" % uids.size()
		_sel_stats_lbl.text = "ПКМ — приказ · [A] — атака в движении · [X] — скрытность"

		# Show first hero if any in multi-selection
		var has_villager := false
		for uid in uids:
			var rec := world.get_unit_record(uid)
			if int(rec.get("kind", -1)) == 0:
				has_villager = true

		if force_rebuild_cmds:
			for c in _sel_multi_grid.get_children():
				c.queue_free()
			for i in range(mini(uids.size(), 18)):
				var uid := uids[i]
				var rec := world.get_unit_record(uid)
				var k: int = int(rec.get("kind", 0))
				var meta: Dictionary = world.units_meta[k] if k < world.units_meta.size() else {}
				var b := _make_hud_btn("", str(meta.get("icon_path", "")), Vector2(40, 40))
				var cap_id := uid
				b.pressed.connect(func() -> void: world.set_selection(PackedInt32Array([cap_id]), -1))
				_sel_multi_grid.add_child(b)

		_rebuild_command_card_if_needed("multi_%s" % ("vill" if has_villager else "mil"), force_rebuild_cmds)
		return

	elif bid >= 0:
		var rec := world.get_building_record(bid)
		if not rec.is_empty():
			var kind: int = int(rec.get("kind", 0))
			var meta: Dictionary = world.buildings_meta[kind] if kind < world.buildings_meta.size() else {}
			_sel_portrait.texture = GameSettings.load_icon(str(meta.get("icon_path", "icons/bldg_jp_tc.png")))
			_sel_name_lbl.text = str(meta.get("name", "Постройка"))
			var hp: float = float(rec.get("hp", 0.0))
			var max_hp: float = maxf(1.0, float(rec.get("max_hp", 1.0)))
			var qinfo: Dictionary = world.sim_bridge.GetBuildingFrontQueue(bid)
			var gar: int = int(qinfo.get("garrison_count", 0))
			_sel_stats_lbl.text = "HP: %d/%d | Гарнизон: %d" % [int(hp), int(max_hp), gar]
			_sel_hp_bar.visible = true
			_sel_hp_bar.max_value = max_hp
			_sel_hp_bar.value = hp
			_sel_multi_grid.visible = false
			_hero_skill_box.visible = false

			var qcount: int = int(qinfo.get("queue_count", 0))
			if qcount > 0:
				_sel_queue_lbl.visible = true
				_sel_queue_bar.visible = true
				_sel_queue_lbl.text = "Очередь обучения: %d" % qcount
				_sel_queue_bar.max_value = maxf(0.1, float(qinfo.get("total", 1.0)))
				_sel_queue_bar.value = float(qinfo.get("progress", 0.0))
			else:
				_sel_queue_lbl.visible = false
				_sel_queue_bar.visible = false

			_rebuild_command_card_if_needed("bldg_%d_%d_%d" % [bid, kind, int(rec.get("team", -1))], force_rebuild_cmds)
			return

	# Nothing selected
	_sel_name_lbl.text = "Клан Сэнгоку · Ками но Куни"
	_sel_stats_lbl.text = "ЛКМ/Рамка: выбор · ПКМ: приказ · [1/2/3]: Кисть · [T]: Время суток"
	_sel_hp_bar.visible = false
	_sel_queue_bar.visible = false
	_sel_queue_lbl.visible = false
	_sel_multi_grid.visible = false
	_hero_skill_box.visible = false
	_rebuild_command_card_if_needed("empty", force_rebuild_cmds)


func _update_hero_skill_bar(hero_id: int, meta: Dictionary) -> void:
	var snap: Dictionary = world.latest_snapshot
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var idx := ids.find(hero_id)
	var lvl := 1
	var mana := 100.0
	var max_mana := 100.0
	if idx >= 0:
		var lvls: PackedInt32Array = snap.get("unit_hero_levels", PackedInt32Array())
		var m_arr: PackedFloat32Array = snap.get("unit_hero_mana", PackedFloat32Array())
		var mm_arr: PackedFloat32Array = snap.get("unit_hero_max_mana", PackedFloat32Array())
		if idx < lvls.size(): lvl = lvls[idx]
		if idx < m_arr.size(): mana = m_arr[idx]
		if idx < mm_arr.size(): max_mana = maxf(1.0, mm_arr[idx])

	_hero_meta_lbl.text = "Ур.%d  Мана %d/%d" % [lvl, int(mana), int(max_mana)]
	_hero_mana_bar.max_value = max_mana
	_hero_mana_bar.value = mana

	var cds: PackedFloat32Array = world.sim_bridge.GetUnitHeroCooldowns(hero_id)
	var skills: Array = meta.get("skills", [])
	for i in range(mini(4, skills.size())):
		var sk: Dictionary = skills[i]
		var btn := _hero_skill_btns[i]
		var cd_v: float = cds[i] if i < cds.size() else 0.0
		var mcost: float = float(sk.get("mana_cost", 0.0))
		btn.text = "[%s] %s" % [str(sk.get("hotkey", str(i + 1))), str(sk.get("short_label", ""))]
		btn.tooltip_text = "%s (%s)\nМана: %.0f | КД: %.0fс\n%s" % [
			str(sk.get("name", "")), str(sk.get("kanji", "")), mcost, float(sk.get("cooldown", 0)), str(sk.get("desc", ""))
		]
		var tex := GameSettings.load_icon(str(sk.get("icon_path", "")))
		if tex != null:
			btn.icon = tex
		btn.disabled = cd_v > 0.1 or mana < mcost
		_hero_skill_cd_lbls[i].text = ("%.0fс" % cd_v) if cd_v > 0.1 else ("%.0f МП" % mcost)


func _rebuild_command_card_if_needed(sig: String, force: bool) -> void:
	if sig == _cmd_signature and not force:
		return
	_cmd_signature = sig
	for c in _cmd_grid.get_children():
		c.queue_free()

	var lp := world.get_local_player_dict()
	var cur_age: int = int(lp.get("age", 1))
	var cur_civ: String = str(lp.get("civ", "oda"))
	var alignment: float = float(lp.get("alignment", 0.0))

	if sig == "unit_0_%d" % world.local_team or sig == "multi_vill":
		_cmd_title.text = "СТРОИТЕЛЬСТВО (18 ПОСТРОЕК · [R] поворот)"
		for bmeta in world.buildings_meta:
			var bkey: String = str(bmeta.get("key", ""))
			var bname: String = str(bmeta.get("name", bkey))
			var age_req: int = int(bmeta.get("age_req", 1))
			var oni_req: float = float(bmeta.get("required_oni_karma", 0.0))
			var locked := (cur_age < age_req) or (oni_req > 0.0 and (-alignment) < oni_req)
			var label := bname.substr(0, 10)
			if oni_req > 0.0 and (-alignment) < oni_req:
				label = "Они≥200"
			elif cur_age < age_req:
				label = "Эп.%d" % age_req
			var btn := _make_hud_btn(label, str(bmeta.get("icon_path", "")), Vector2(72, 58), Color(0.26, 0.12, 0.14) if oni_req > 0 else Color(0.16, 0.15, 0.22))
			btn.disabled = locked
			btn.tooltip_text = "%s\nД:%d П:%d З:%d К:%d\n%s" % [
				bname, int(bmeta.get("wood", 0)), int(bmeta.get("food", 0)), int(bmeta.get("gold", 0)), int(bmeta.get("stone", 0)), str(bmeta.get("description", ""))
			]
			var rad: float = float(bmeta.get("radius", 2.5))
			btn.pressed.connect(func() -> void: cam_input.start_build_mode(bkey, rad))
			_cmd_grid.add_child(btn)

	elif sig.begins_with("bldg_"):
		var bid := world.selected_building_id
		var rec := world.get_building_record(bid)
		if rec.is_empty() or int(rec.get("team", -1)) != world.local_team:
			_cmd_title.text = "ЧУЖАЯ ПОСТРОЙКА"
			return
		var bkind: int = int(rec.get("kind", 0))
		var bmeta: Dictionary = world.buildings_meta[bkind]
		_cmd_title.text = "ОБУЧЕНИЕ И ТЕХНОЛОГИИ · %s" % str(bmeta.get("name", ""))

		# 1. Trainable units
		for ukey in bmeta.get("trainable_units", []):
			var umeta := _find_unit_meta_by_key(str(ukey))
			if umeta.is_empty():
				continue
			var civ_only: String = str(umeta.get("civ_only", ""))
			if not civ_only.is_empty() and civ_only != cur_civ:
				continue
			var age_req: int = int(umeta.get("age_req", 1))
			var btn := _make_hud_btn(str(umeta.get("name", ukey)).substr(0, 10), str(umeta.get("icon_path", "")), Vector2(72, 58), Color(0.16, 0.24, 0.20))
			btn.disabled = cur_age < age_req
			btn.tooltip_text = "%s (Эп.%d)\nД:%d П:%d З:%d К:%d\n%s" % [
				str(umeta.get("name", "")), age_req, int(umeta.get("wood", 0)), int(umeta.get("food", 0)), int(umeta.get("gold", 0)), int(umeta.get("stone", 0)), str(umeta.get("description", ""))
			]
			var cap_uk := str(ukey)
			btn.pressed.connect(func() -> void:
				world.sim_bridge.CmdTrain(bid, cap_uk)
				_play_click()
			)
			_cmd_grid.add_child(btn)

		# 2. Town Center Age-Up, Emergency Town Guards & Ungarrison
		if bkind == 0:
			if cur_age < 4:
				var next_age := cur_age + 1
				var age_btn := _make_hud_btn("Эпоха %s" % AGE_META[next_age]["roman"], str(AGE_META[next_age]["icon"]), Vector2(72, 58), Color(0.46, 0.34, 0.12))
				age_btn.tooltip_text = "Переход в эпоху %s (%s)" % [AGE_META[next_age]["name"], AGE_META[next_age]["kanji"]]
				age_btn.pressed.connect(func() -> void:
					world.sim_bridge.CmdAgeUp(bid)
					_play_click()
				)
				_cmd_grid.add_child(age_btn)
			var guard_btn := _make_hud_btn("Ополчение", "icons/unit_ashigaru.png", Vector2(72, 58), Color(0.50, 0.20, 0.14))
			guard_btn.tooltip_text = "Созвать экстренную стражу усадьбы!"
			guard_btn.pressed.connect(func() -> void:
				world.sim_bridge.CmdCallTownGuards(bid)
				_play_click()
			)
			_cmd_grid.add_child(guard_btn)
			var ungar := _make_hud_btn("Выпустить", "icons/unit_villager.png", Vector2(72, 58), Color(0.20, 0.24, 0.32))
			ungar.pressed.connect(func() -> void: world.sim_bridge.CmdUngarrison(bid))
			_cmd_grid.add_child(ungar)

		# 3. Castle Gate Lock [L]
		if bkind == 14:
			var lock_btn := _make_hud_btn("Запереть [L]", "icons/bldg_jp_gate.png", Vector2(72, 58), Color(0.42, 0.22, 0.16))
			lock_btn.pressed.connect(func() -> void: world.sim_bridge.CmdToggleGateLock(bid))
			_cmd_grid.add_child(lock_btn)

		# 4. Hero Altar Pray to Kitsune
		if bkind == 16:
			var pray_btn := _make_hud_btn("Молитва", "icons/yokai_kitsune.png", Vector2(72, 58), Color(0.48, 0.38, 0.14))
			pray_btn.tooltip_text = "Молитва Кицунэ (+Карма Света и Дух Ками)"
			pray_btn.pressed.connect(func() -> void:
				world.sim_bridge.CmdPrayAltar(bid)
				_play_click()
			)
			_cmd_grid.add_child(pray_btn)

		# 5. Market Trade Buy / Sell
		if bkind == 11:
			for res_spec in [["wood", "Дерево"], ["food", "Рис"], ["stone", "Камень"]]:
				var rk: String = res_spec[0]
				var rl: String = res_spec[1]
				var buy_b := _make_hud_btn("+%s" % rl, "icons/tech_market_koban.png", Vector2(72, 58), Color(0.18, 0.34, 0.22))
				buy_b.tooltip_text = "Купить 100 %s за золото" % rl
				buy_b.pressed.connect(func() -> void: world.sim_bridge.CmdTrade(rk, true))
				_cmd_grid.add_child(buy_b)
				var sell_b := _make_hud_btn("-%s" % rl, "icons/tech_market_koban.png", Vector2(72, 58), Color(0.38, 0.26, 0.14))
				sell_b.tooltip_text = "Продать 100 %s за золото" % rl
				sell_b.pressed.connect(func() -> void: world.sim_bridge.CmdTrade(rk, false))
				_cmd_grid.add_child(sell_b)

		# 6. Researchable Techs
		for tkey in bmeta.get("researchable_techs", []):
			var tmeta := _find_tech_meta_by_key(str(tkey))
			if tmeta.is_empty():
				continue
			var age_req: int = int(tmeta.get("age_req", 1))
			var tbtn := _make_hud_btn(str(tmeta.get("name", tkey)).substr(0, 10), str(tmeta.get("icon_path", "")), Vector2(72, 58), Color(0.22, 0.18, 0.32))
			tbtn.disabled = cur_age < age_req
			tbtn.tooltip_text = "%s (Эп.%d)\nД:%d П:%d З:%d К:%d\n%s" % [
				str(tmeta.get("name", "")), age_req, int(tmeta.get("wood", 0)), int(tmeta.get("food", 0)), int(tmeta.get("gold", 0)), int(tmeta.get("stone", 0)), str(tmeta.get("description", ""))
			]
			var cap_tk := str(tkey)
			tbtn.pressed.connect(func() -> void:
				world.sim_bridge.CmdResearch(bid, cap_tk)
				_play_click()
			)
			_cmd_grid.add_child(tbtn)

	elif sig.begins_with("unit_") or sig == "multi_mil":
		_cmd_title.text = "ТАКТИКА, СТОЙКИ И ПОСТРОЕНИЯ"
		var atk_b := _make_hud_btn("Атака [A]", "icons/tech_bushido.png", Vector2(72, 58), Color(0.52, 0.18, 0.16))
		atk_b.pressed.connect(func() -> void:
			cam_input.input_mode = RtsCameraInput.InputMode.ATTACK_MOVE
			cam_input.mode_changed.emit("attack_move", "Атака в движении (ЛКМ)")
		)
		_cmd_grid.add_child(atk_b)

		for st_spec in [["aggressive", "Агрессия"], ["defensive", "Защита"], ["stand_ground", "Держать"]]:
			var skey: String = st_spec[0]
			var b := _make_hud_btn(str(st_spec[1]), "icons/tech_oyoroi_armor.png", Vector2(72, 58), Color(0.22, 0.20, 0.30))
			b.pressed.connect(func() -> void: world.sim_bridge.CmdSetStance(world.selected_unit_ids, skey))
			_cmd_grid.add_child(b)

		for fm_spec in [["line", "Шеренга"], ["box", "Каре"], ["staggered", "Рассыпн."]]:
			var fkey: String = fm_spec[0]
			var b := _make_hud_btn(str(fm_spec[1]), "icons/tech_straw_sandals.png", Vector2(72, 58), Color(0.18, 0.26, 0.28))
			b.pressed.connect(func() -> void: world.sim_bridge.CmdSetFormation(world.selected_unit_ids, fkey))
			_cmd_grid.add_child(b)

		var stealth_b := _make_hud_btn("Тень [X]", "icons/skill_stealth.png", Vector2(72, 58), Color(0.26, 0.16, 0.38))
		stealth_b.tooltip_text = "Скрытность Синоби / Дзёнина Ига"
		stealth_b.pressed.connect(func() -> void: world.sim_bridge.CmdActivateStealth(world.selected_unit_ids))
		_cmd_grid.add_child(stealth_b)

		if bool(lp.get("sunmo_unlocked", false)):
			var sunmo_b := _make_hud_btn("Дар Суньмо", "icons/tech_shinto_blessing.png", Vector2(72, 58), Color(0.16, 0.44, 0.42))
			sunmo_b.pressed.connect(func() -> void: world.sim_bridge.CmdCastSunmoGift())
			_cmd_grid.add_child(sunmo_b)
	else:
		_cmd_title.text = "БЫСТРЫЕ ДЕЙСТВИЯ КЛАНА"
		var home_b := _make_hud_btn("База [Home]", "icons/bldg_jp_tc.png", Vector2(72, 58))
		home_b.pressed.connect(func() -> void: cam_input.jump_to_world(world.get_local_base_position()))
		_cmd_grid.add_child(home_b)
		var time_b := _make_hud_btn("Сутки [T]", "icons/skill_solar_zenith.png", Vector2(72, 58))
		time_b.pressed.connect(func() -> void: world.cycle_time_of_day())
		_cmd_grid.add_child(time_b)
		var cfg_b := _make_hud_btn("Графика", "icons/age_sengoku.png", Vector2(72, 58))
		cfg_b.pressed.connect(toggle_pause_modal)
		_cmd_grid.add_child(cfg_b)


# =============================================================================
# 5. Signal Handlers & Helpers
# =============================================================================

func _find_unit_meta_by_key(ukey: String) -> Dictionary:
	for u in world.units_meta:
		if str(u.get("key", "")) == ukey:
			return u
	return {}


func _find_tech_meta_by_key(tkey: String) -> Dictionary:
	for t in world.techs_meta:
		if str(t.get("key", "")) == tkey:
			return t
	return {}


func _on_mode_changed(mname: String, detail: String) -> void:
	if mname == "normal":
		_mode_banner.visible = false
	else:
		_mode_banner.visible = true
		_mode_lbl.text = "Режим: %s %s  (ПКМ / Esc — отмена)" % [mname.to_upper(), detail]


func _on_time_phase_changed(phase_name: String) -> void:
	if _btn_time != null:
		_btn_time.text = "%s [T]" % phase_name.split(" ")[0]


func _cycle_speed() -> void:
	_speed_idx = (_speed_idx + 1) % SPEEDS.size()
	var spd: float = SPEEDS[_speed_idx]
	_btn_speed.text = "%.1fx" % spd
	if world.sim_bridge != null:
		world.sim_bridge.SetGameSpeed(spd)


func toggle_pause_modal() -> void:
	if _settings_modal.visible:
		_settings_modal.close_modal()
	else:
		_paused_by_modal = true
		if world.sim_bridge != null:
			world.sim_bridge.SetPaused(true)
		_settings_modal.open_modal()


func _on_settings_closed() -> void:
	if _paused_by_modal:
		_paused_by_modal = false
		if world.sim_bridge != null:
			world.sim_bridge.SetPaused(false)


func _on_reveal_toggled(revealed: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.reveal_map = revealed
	if world.sim_bridge != null:
		world.sim_bridge.CmdSetRevealMap(revealed)


func _on_restart_match() -> void:
	get_tree().reload_current_scene()


func _on_return_to_menu() -> void:
	if world.sim_bridge != null:
		world.sim_bridge.StopMatch()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _toggle_hud_visibility() -> void:
	_hud_visible = not _hud_visible
	_root.visible = _hud_visible


func _toggle_perf_visibility() -> void:
	_perf_visible = not _perf_visible
	_perf_panel.visible = _perf_visible


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)
