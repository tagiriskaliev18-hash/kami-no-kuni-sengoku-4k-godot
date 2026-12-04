extends Node3D

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Living Key-Art Main Menu
# Studio Ghibli × Vagabond × Okami Painted Key Art (2560x1440) brought alive:
#   - Silky Ken Burns breathing scale (1.035 <-> 1.065) + damped mouse parallax (±14px)
#   - Gentle warm golden diagonal sunbeam shimmer over Mt. Fuji & upper-right sky
#   - 24 graceful foreground painted 2D sakura petals drifting across the canvas
#   - Strict Dedicated-Page Navigation:
#       HOME (floating left calligraphy masthead + 5 clean items ONLY)
#       -> SKIRMISH Setup Washi Scroll Page (HOME hidden!)
#       -> TRAINING Setup Washi Scroll Page (HOME hidden!)
#       -> MULTIPLAYER Lobby Page (HOME hidden!)
#       -> SETTINGS Page with Diagnostics (HOME hidden!)
# =============================================================================

enum MenuPage {
	HOME,
	SKIRMISH,
	TRAINING,
	MULTIPLAYER,
	SETTINGS,
}

const MULTIPLAYER_LOBBY_SCRIPT := preload("res://scripts/net/MultiplayerLobbyModal.gd")
const KEYART_FILENAME := "main_menu_keyart.png"

const CLAN_DEFS := [
	{
		"key": "oda", "name": "Клан Ода", "name_en": "Clan Oda", "short": "Ода", "short_en": "Oda", "kanji": "織田", "color": "#c93126",
		"icon": "icons/civ_oda.png", "unit_icon": "icons/unit_oda_tanegashima.png",
		"unique": "Залповый стрелок Ода — двойной залп тэппо",
		"unique_en": "Oda Three-Rank Tanegashima — double armor-piercing teppo volley",
		"bonuses": "Асигару дешевле на 20%  ·  Стрелки +15% к урону  ·  Кузницы на 15% быстрее",
		"bonuses_en": "Ashigaru 20% cheaper  ·  Gunpowder +15% damage  ·  Forges 15% faster"
	},
	{
		"key": "takeda", "name": "Клан Такэда", "name_en": "Clan Takeda", "short": "Такэда", "short_en": "Takeda", "kanji": "武田", "color": "#d97724",
		"icon": "icons/civ_takeda.png", "unit_icon": "icons/unit_takeda_akazonae.png",
		"unique": "Алый всадник Акадзонаэ — огненный натиск",
		"unique_en": "Takeda Akazonae — fiery shock cavalry charge",
		"bonuses": "Конница +20% здоровья и +10% скорости  ·  Фермы дешевле на 25%  ·  Дух +15%",
		"bonuses_en": "Cavalry +20% HP & +10% speed  ·  Farms 25% cheaper  ·  Spirit +15%"
	},
	{
		"key": "tokugawa", "name": "Клан Токугава", "name_en": "Clan Tokugawa", "short": "Токугава", "short_en": "Tokugawa", "kanji": "徳川", "color": "#2458a8",
		"icon": "icons/civ_tokugawa.png", "unit_icon": "icons/unit_tokugawa_hatamoto.png",
		"unique": "Страж Хатамото — элитная броня и аура защиты",
		"unique_en": "Hatamoto Guard — heavy armor & allied damage reduction aura",
		"bonuses": "Прочность зданий растёт с эпохой  ·  Добыча камня +20%  ·  Святилища +25% духа",
		"bonuses_en": "Building HP scales per Age  ·  Stone +20%  ·  Shrines +25% Spirit"
	},
	{
		"key": "iga", "name": "Клан Ига", "name_en": "Clan Iga", "short": "Ига", "short_en": "Iga", "kanji": "伊賀", "color": "#6b38ab",
		"icon": "icons/civ_iga.png", "unit_icon": "icons/unit_iga_jonin.png",
		"unique": "Дзёнин Ига — веер ядовитых кунаев",
		"unique_en": "Iga Jonin — triple fan of poisoned kunai",
		"bonuses": "Пехота быстрее на 12%  ·  Золото за каждого поверженного  ·  Быстрый рывок",
		"bonuses_en": "Infantry 12% faster  ·  Gold bounty per kill  ·  Faster smoke dash"
	},
	{
		"key": "uesugi", "name": "Клан Уэсуги", "name_en": "Clan Uesugi", "short": "Уэсуги", "short_en": "Uesugi", "kanji": "上杉", "color": "#1f7a73",
		"icon": "icons/civ_uesugi.png", "unit_icon": "icons/unit_uesugi_yamabushi.png",
		"unique": "Оммёдзи Ямабуси — духовные взрывы и исцеление",
		"unique_en": "Yamabushi Mystic — ranged AoE spirit orbs & healing",
		"bonuses": "Самураи и монахи +15% здоровья  ·  Силы Кисти дешевле на 15%  ·  Дух в бою",
		"bonuses_en": "Samurai & Monks +15% HP & regen  ·  Brush powers 15% cheaper  ·  Spirit on kill"
	},
]

# Living 2D Key-Art backdrop state
var _anim_time: float = 0.0
var _bg_stage: Control
var _keyart_rect: TextureRect
var _sunbeam_overlay: _SunbeamPulseOverlay
var _sakura_overlay: _SakuraPetalsOverlay
var _parallax_cur: Vector2 = Vector2.ZERO
var _parallax_target: Vector2 = Vector2.ZERO

# Dedicated Page Roots (STRICT single-page display — never stacked!)
var _ui_layer: CanvasLayer
var _ui_root: Control
var _home_page: Control
var _skirmish_page: Control
var _training_page: Control
var _settings_modal: SettingsModal
var _mp_lobby: Control
var _active_page: int = MenuPage.HOME

# Shared Clan selection state across Skirmish & Training setup scrolls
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
var _team_mode_opt: OptionButton
var _roster_box: VBoxContainer
var _roster_rows: Array[Dictionary] = []
var _team_warn_lbl: Label
var _skirmish_cta: Button
var _reveal_check: CheckBox
var _current_team_mode_key: String = "ffa"
var _syncing_skirmish_teams: bool = false

const TEAM_PRESETS := [
	{"key": "ffa", "label": "Каждый за себя (FFA)", "label_en": "Free For All (FFA)", "players": 0, "teams": []},
	{"key": "diplomacy", "label": "Дипломатия (союзы в бою)", "label_en": "Diplomacy (Dynamic Alliances)", "players": 0, "teams": []},
	{"key": "2v2", "label": "Команды 2 на 2", "label_en": "Teams 2 vs 2", "players": 4, "teams": [0, 0, 1, 1]},
	{"key": "3v3", "label": "Команды 3 на 3", "label_en": "Teams 3 vs 3", "players": 6, "teams": [0, 0, 0, 1, 1, 1]},
	{"key": "1v2", "label": "Команды 1 на 2", "label_en": "Teams 1 vs 2", "players": 3, "teams": [0, 1, 1]},
	{"key": "2v1", "label": "Команды 2 на 1", "label_en": "Teams 2 vs 1", "players": 3, "teams": [0, 0, 1]},
	{"key": "2v3", "label": "Команды 2 на 3", "label_en": "Teams 2 vs 3", "players": 5, "teams": [0, 0, 1, 1, 1]},
	{"key": "2v2v2", "label": "Команды 2 на 2 на 2", "label_en": "Teams 2 vs 2 vs 2", "players": 6, "teams": [0, 0, 1, 1, 2, 2]},
	{"key": "custom", "label": "Вручную", "label_en": "Custom Teams", "players": 0, "teams": []},
]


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
		if gs.has_signal("language_changed"):
			gs.language_changed.connect(_on_language_changed)

	_build_living_keyart_backdrop()
	_build_menu_ui()
	_build_language_quick_toggle()
	_apply_preset()
	_refresh_clan_visuals()
	Loc.apply_to_tree(self)

	# Check QA CLI flags (--open-scroll / --open-training / --open-settings / --open-mp / --open-mp-room)
	var start_page := MenuPage.HOME
	var qa_mp_room := false
	var qa_mp_clan := "takeda"
	for arg in OS.get_cmdline_user_args():
		if arg == "--open-scroll":
			start_page = MenuPage.SKIRMISH
		elif arg == "--open-training":
			start_page = MenuPage.TRAINING
		elif arg == "--open-settings":
			start_page = MenuPage.SETTINGS
		elif arg == "--open-mp":
			start_page = MenuPage.MULTIPLAYER
		elif arg == "--open-mp-room":
			start_page = MenuPage.MULTIPLAYER
			qa_mp_room = true
		elif arg.begins_with("--mp-clan="):
			qa_mp_clan = arg.substr("--mp-clan=".length()).strip_edges()
	_switch_page(start_page, true)
	if qa_mp_room and _mp_lobby != null and _mp_lobby.has_method("open_qa_cloud_room"):
		_mp_lobby.open_qa_cloud_room(qa_mp_clan)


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
	var dt := minf(delta, 0.05)
	_anim_time += dt

	# Smooth Ken Burns breathing scale (1.035 <-> 1.065) + silky damped mouse-cursor parallax (±14px)
	var vp := get_viewport()
	if vp != null and _keyart_rect != null and _bg_stage != null:
		var vp_sz := vp.get_visible_rect().size
		if vp_sz.x > 10.0 and vp_sz.y > 10.0:
			var mpos := vp.get_mouse_position()
			var nx := clampf((mpos.x / vp_sz.x) * 2.0 - 1.0, -1.0, 1.0)
			var ny := clampf((mpos.y / vp_sz.y) * 2.0 - 1.0, -1.0, 1.0)
			# Subtle composition shift when viewing left-aligned setup scrolls
			var page_shift_x := -10.0 if (_active_page == MenuPage.SKIRMISH or _active_page == MenuPage.TRAINING) else 0.0
			_parallax_target = Vector2(-nx * 14.0 + page_shift_x, -ny * 9.0)
			_parallax_cur = _parallax_cur.lerp(_parallax_target, 1.0 - exp(-4.8 * dt))

			var kb_scale := 1.050 + sin(_anim_time * 0.42) * 0.015
			var drift_x := sin(_anim_time * 0.24) * 5.0
			var drift_y := cos(_anim_time * 0.19) * 3.0

			_keyart_rect.pivot_offset = _keyart_rect.size * 0.5
			_keyart_rect.scale = Vector2(kb_scale, kb_scale)
			_keyart_rect.position = Vector2(_parallax_cur.x + drift_x, _parallax_cur.y + drift_y)

	if _sunbeam_overlay != null:
		_sunbeam_overlay.advance(dt)
	if _sakura_overlay != null:
		_sakura_overlay.advance(dt, _parallax_cur * 0.45)


# =============================================================================
# 1. Museum-Grade Painted Key Art Canvas + Sunbeam Pulse + 2D Sakura Petals
# =============================================================================

func _build_living_keyart_backdrop() -> void:
	var bg_layer := CanvasLayer.new()
	bg_layer.name = "KeyArtBackdropLayer"
	bg_layer.layer = 1
	add_child(bg_layer)

	_bg_stage = Control.new()
	_bg_stage.name = "KeyArtStage"
	_bg_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_stage.clip_contents = true
	_bg_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_layer.add_child(_bg_stage)

	# Deep twilight indigo safety fill behind Ken Burns margins
	var base_fill := ColorRect.new()
	base_fill.color = Color(0.055, 0.075, 0.120, 1.0)
	base_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_stage.add_child(base_fill)

	# Full-bleed 2560x1440 Painted Studio Ghibli × Vagabond × Okami Key Art
	_keyart_rect = TextureRect.new()
	_keyart_rect.name = "PaintedKeyArt"
	_keyart_rect.texture = JapaneseUiTheme.load_ui_tex(KEYART_FILENAME)
	_keyart_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_keyart_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_keyart_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_keyart_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_keyart_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_stage.add_child(_keyart_rect)

	# Gentle pulsing warm golden diagonal sunbeams over the upper-right sky & Fuji
	_sunbeam_overlay = _SunbeamPulseOverlay.new()
	_sunbeam_overlay.name = "GoldenSunbeamPulse"
	_sunbeam_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sunbeam_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_stage.add_child(_sunbeam_overlay)

	# 24 graceful foreground painted 2D sakura petals drifting softly across the canvas
	_sakura_overlay = _SakuraPetalsOverlay.new()
	_sakura_overlay.name = "DriftingSakuraPetals2D"
	_sakura_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sakura_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_stage.add_child(_sakura_overlay)


# =============================================================================
# 2. Dedicated-Page Editorial UI (HOME / SKIRMISH / TRAINING / MP / SETTINGS)
# =============================================================================

func _build_menu_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "MainMenuUiLayer"
	_ui_layer.layer = 5
	add_child(_ui_layer)

	_ui_root = Control.new()
	_ui_root.name = "MainMenuRoot"
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	_home_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_home_page)

	# Delicate twilight-indigo edge feather over the left pine silhouettes (preserves key art depth!)
	var grad := Gradient.new()
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(0.032, 0.042, 0.072, 0.56))
	grad.add_point(0.45, Color(0.032, 0.042, 0.072, 0.24))
	grad.set_offset(grad.get_point_count() - 1, 1.0)
	grad.set_color(grad.get_point_count() - 1, Color(0.032, 0.042, 0.072, 0.0))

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
	left_wash.anchor_right = 0.34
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
	col.offset_right = 460.0
	col.offset_top = 56.0
	col.offset_bottom = -52.0
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_page.add_child(col)

	var kanji_row := HBoxContainer.new()
	kanji_row.add_theme_constant_override("separation", 16)
	kanji_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(kanji_row)

	var kanji_lbl := Label.new()
	kanji_lbl.text = "神の国"
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		kanji_lbl.add_theme_font_override("font", kf)
	kanji_lbl.add_theme_font_size_override("font_size", 64)
	kanji_lbl.add_theme_color_override("font_color", Color(1.0, 0.965, 0.86))
	kanji_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.025, 0.05, 0.90))
	kanji_lbl.add_theme_constant_override("shadow_offset_x", 3)
	kanji_lbl.add_theme_constant_override("shadow_offset_y", 3)
	kanji_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kanji_row.add_child(kanji_lbl)

	var stamp := JapaneseUiTheme.make_hanko_stamp(Vector2(54.0, 54.0), -6.0)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kanji_row.add_child(stamp)

	var title_lbl := Label.new()
	title_lbl.text = "KAMI NO KUNI"
	JapaneseUiTheme.style_display_label(title_lbl, 31, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title_lbl)

	var div := JapaneseUiTheme.make_brush_divider(9.0, Color(1.0, 0.90, 0.56, 0.94))
	div.custom_minimum_size = Vector2(316.0, 9.0)
	div.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(div)

	var sub_lbl := Label.new()
	sub_lbl.text = "Сказание эпохи Сэнгоку"
	JapaneseUiTheme.style_display_label(sub_lbl, 18, Color(1.0, 0.97, 0.90, 0.98), true)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub_lbl)

	var top_sp := Control.new()
	top_sp.custom_minimum_size = Vector2(0.0, 42.0)
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top_sp)

	# STRICT 5-ITEM VERTICAL NAVIGATION STACK (zero parentheses, zero debug modes!)
	var nav_stack := VBoxContainer.new()
	nav_stack.add_theme_constant_override("separation", 8)
	nav_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nav_stack)

	var nav_items := [
		{ "label": "Новая битва",   "action": func() -> void: _open_skirmish_preset("ffa") },
		{ "label": "Обучение",      "action": func() -> void: _launch_match("tutorial") },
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
	JapaneseUiTheme.style_display_label(lbl, 25, Color(0.995, 0.97, 0.90), true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(lbl)

	btn.mouse_entered.connect(func() -> void:
		if not is_instance_valid(btn) or not btn.is_inside_tree():
			return
		var tw := btn.create_tween()
		tw.set_parallel(true)
		tw.tween_property(brush, "modulate:a", 0.94, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl, "offset_left", 22.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.995, 0.95))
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
		lbl.add_theme_color_override("font_color", Color(0.995, 0.97, 0.90))
	)

	btn.pressed.connect(func() -> void:
		_play_click()
		handler.call()
	)
	return btn


# =============================================================================
# 3. Dedicated Sunlit Cream Washi Scroll Setup Pages (SKIRMISH & TRAINING)
# =============================================================================

func _build_washi_setup_shell(page_name: String, title_ru: String, kanji_mark: String) -> Dictionary:
	var page := Control.new()
	page.name = page_name
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.visible = false
	_ui_root.add_child(page)

	# Subtle twilight veil behind the scroll so the sunlit right-side Samurai, Wolf, Fuji & Dragon stay luminous!
	var veil := ColorRect.new()
	veil.color = Color(0.025, 0.032, 0.058, 0.34)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(veil)

	# Dock the Washi emakimono scroll cleanly on the LEFT over the dark pines so the Samurai, Wolf, Torii & Fuji shine on the right!
	var align_box := HBoxContainer.new()
	align_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	align_box.offset_left = 56.0
	align_box.offset_right = -56.0
	align_box.offset_top = 42.0
	align_box.offset_bottom = -42.0
	align_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(align_box)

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

	var right_art_sp := Control.new()
	right_art_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_art_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	align_box.add_child(right_art_sp)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	parchment.add_child(body)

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
		n_lbl.set_meta("_loc_en", str(cd["short_en"]))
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
	c_title.set_meta("_loc_dynamic", true)
	JapaneseUiTheme.style_display_label(c_title, 18, JapaneseUiTheme.COL_CRIMSON_INK, false)
	tv.add_child(c_title)

	var c_uniq := Label.new()
	c_uniq.set_meta("_loc_dynamic", true)
	c_uniq.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(c_uniq, 14, JapaneseUiTheme.COL_SUMI_INK, true)
	tv.add_child(c_uniq)

	var c_bon := Label.new()
	c_bon.set_meta("_loc_dynamic", true)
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
	for pc in [2, 3, 4, 5, 6]:
		_players_opt.add_item(JapaneseUiTheme.format_clan_count(pc), pc)
	_players_opt.select(0)
	_players_opt.add_theme_font_size_override("font_size", 15)
	_players_opt.item_selected.connect(func(_i: int) -> void: _on_skirmish_players_changed())
	JapaneseUiTheme.apply_urushi_button(_players_opt, Color.WHITE, 14, 6, false, false)
	cfg.add_child(_players_opt)

	cfg.add_child(_make_washi_field_label("Формат команд"))
	_team_mode_opt = OptionButton.new()
	_team_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_team_mode_opt.custom_minimum_size = Vector2(0.0, 40.0)
	for tidx in range(TEAM_PRESETS.size()):
		var tp: Dictionary = TEAM_PRESETS[tidx]
		_team_mode_opt.add_item(str(tp["label"]), tidx)
	_team_mode_opt.select(0)
	_team_mode_opt.add_theme_font_size_override("font_size", 15)
	_team_mode_opt.item_selected.connect(func(idx: int) -> void: _on_team_mode_selected(idx))
	JapaneseUiTheme.apply_urushi_button(_team_mode_opt, Color.WHITE, 14, 6, false, false)
	cfg.add_child(_team_mode_opt)

	var roster_panel := PanelContainer.new()
	var rp_st := StyleBoxFlat.new()
	rp_st.bg_color = Color(0.945, 0.896, 0.796, 0.90)
	rp_st.border_color = Color(0.62, 0.48, 0.28, 0.55)
	rp_st.set_border_width_all(1)
	rp_st.set_corner_radius_all(8)
	rp_st.set_content_margin_all(10)
	roster_panel.add_theme_stylebox_override("panel", rp_st)
	body.add_child(roster_panel)

	var rv_outer := VBoxContainer.new()
	rv_outer.add_theme_constant_override("separation", 6)
	roster_panel.add_child(rv_outer)

	var rh_lbl := Label.new()
	rh_lbl.text = "СОСТАВ КОМАНД И КЛАНЫ"
	JapaneseUiTheme.style_ui_bold_label(rh_lbl, 12, JapaneseUiTheme.COL_CRIMSON_INK)
	rv_outer.add_child(rh_lbl)

	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override("separation", 4)
	rv_outer.add_child(_roster_box)

	var default_cycle := ["oda", "takeda", "tokugawa", "iga", "uesugi", "oda"]
	_roster_rows.clear()
	for sidx in range(6):
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 8)
		_roster_box.add_child(rrow)

		var sl_lbl := Label.new()
		sl_lbl.custom_minimum_size = Vector2(96.0, 0.0)
		sl_lbl.text = "Игрок (Вы)" if sidx == 0 else ("ИИ #%d" % sidx)
		JapaneseUiTheme.style_sumi_label(sl_lbl, 13, JapaneseUiTheme.COL_CRIMSON_INK if sidx == 0 else JapaneseUiTheme.COL_SUMI_INK, sidx == 0)
		rrow.add_child(sl_lbl)

		var c_opt := OptionButton.new()
		c_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c_opt.custom_minimum_size = Vector2(0.0, 30.0)
		c_opt.add_theme_font_size_override("font_size", 13)
		for cd_i in range(CLAN_DEFS.size()):
			var cd: Dictionary = CLAN_DEFS[cd_i]
			c_opt.add_item("%s · %s" % [str(cd["name"]), str(cd["kanji"])], cd_i)
		var def_civ: String = default_cycle[sidx]
		for cd_i in range(CLAN_DEFS.size()):
			if str(CLAN_DEFS[cd_i]["key"]) == def_civ:
				c_opt.select(cd_i)
				break
		var row_slot := sidx
		c_opt.item_selected.connect(func(cidx: int) -> void:
			if row_slot == 0 and cidx >= 0 and cidx < CLAN_DEFS.size():
				_selected_civ = str(CLAN_DEFS[cidx]["key"])
				_refresh_clan_visuals()
		)
		JapaneseUiTheme.apply_urushi_button(c_opt, Color.WHITE, 12, 4, false, false)
		rrow.add_child(c_opt)

		var t_opt := OptionButton.new()
		t_opt.custom_minimum_size = Vector2(130.0, 30.0)
		t_opt.add_theme_font_size_override("font_size", 13)
		for team_i in range(6):
			t_opt.add_item("Команда %d" % (team_i + 1), team_i)
		t_opt.select(sidx)
		t_opt.item_selected.connect(func(_ti: int) -> void: _on_roster_team_changed())
		JapaneseUiTheme.apply_urushi_button(t_opt, Color.WHITE, 12, 4, false, false)
		rrow.add_child(t_opt)

		_roster_rows.append({"row": rrow, "label": sl_lbl, "civ": c_opt, "team": t_opt})

	_team_warn_lbl = Label.new()
	_team_warn_lbl.visible = false
	_team_warn_lbl.text = "Выберите минимум 2 разные команды для запуска битвы."
	JapaneseUiTheme.style_sumi_label(_team_warn_lbl, 13, JapaneseUiTheme.COL_CRIMSON_INK, true)
	rv_outer.add_child(_team_warn_lbl)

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

	_skirmish_cta = Button.new()
	_skirmish_cta.text = "Начать поход"
	_skirmish_cta.custom_minimum_size = Vector2(280.0, 54.0)
	_skirmish_cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_skirmish_cta.add_theme_font_size_override("font_size", 20)
	JapaneseUiTheme.apply_hanko_button(_skirmish_cta, 26, 8, Color.WHITE, true)
	_skirmish_cta.pressed.connect(func() -> void: _launch_match("skirmish"))
	body.add_child(_skirmish_cta)
	_sync_skirmish_roster()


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
# 4. Dedicated Page State Machine & Match Launchers
# =============================================================================

func _switch_page(target: int, instant: bool = false) -> void:
	_active_page = target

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

	if target == MenuPage.HOME:
		if not instant:
			JapaneseUiTheme.reveal_modal_centered(_home_page, 0.20)
	elif target == MenuPage.SKIRMISH:
		_refresh_clan_visuals()
		Loc.apply_to_tree(self)
		if not instant:
			JapaneseUiTheme.reveal_modal_centered(_skirmish_page, 0.18)
	elif target == MenuPage.TRAINING:
		_refresh_clan_visuals()
		Loc.apply_to_tree(self)
		if not instant:
			JapaneseUiTheme.reveal_modal_centered(_training_page, 0.18)
	elif target == MenuPage.SETTINGS:
		if _settings_modal != null:
			_settings_modal.open_settings()
	elif target == MenuPage.MULTIPLAYER:
		_open_multiplayer_lobby()


func _refresh_clan_visuals() -> void:
	var en := Loc.is_en()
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
			var cname := str(cd["name_en"]) if en else str(cd["name"])
			var full_title := "%s  ·  %s" % [cname, str(cd["kanji"])]
			var uniq_str := ("Unique Unit: %s" % str(cd["unique_en"])) if en else ("Уникальный воин: %s" % str(cd["unique"]))
			var bon_str := str(cd["bonuses_en"]) if en else str(cd["bonuses"])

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

	if not _roster_rows.is_empty():
		var c_opt0: OptionButton = _roster_rows[0]["civ"]
		for cd_i in range(CLAN_DEFS.size()):
			if str(CLAN_DEFS[cd_i]["key"]) == _selected_civ:
				c_opt0.select(cd_i)
				break


func _open_skirmish_preset(preset_key: String) -> void:
	_current_team_mode_key = preset_key
	if _team_mode_opt != null:
		for i in range(TEAM_PRESETS.size()):
			if str(TEAM_PRESETS[i]["key"]) == preset_key:
				_syncing_skirmish_teams = true
				_team_mode_opt.select(i)
				_syncing_skirmish_teams = false
				_on_team_mode_selected(i)
				break
	_switch_page(MenuPage.SKIRMISH)


func _on_team_mode_selected(idx: int) -> void:
	if _syncing_skirmish_teams or idx < 0 or idx >= TEAM_PRESETS.size():
		return
	var tp: Dictionary = TEAM_PRESETS[idx]
	var key: String = str(tp["key"])
	_current_team_mode_key = key
	_syncing_skirmish_teams = true
	var p_need := int(tp.get("players", 0))
	if p_need >= 2 and _players_opt != null:
		for pi in range(_players_opt.item_count):
			if _players_opt.get_item_id(pi) == p_need:
				_players_opt.select(pi)
				break
	var teams_arr: Array = tp.get("teams", [])
	for sidx in range(_roster_rows.size()):
		var t_opt: OptionButton = _roster_rows[sidx]["team"]
		if key == "ffa" or key == "diplomacy":
			t_opt.select(sidx)
		elif not teams_arr.is_empty() and sidx < teams_arr.size():
			t_opt.select(clampi(int(teams_arr[sidx]), 0, 5))
		elif key != "custom":
			t_opt.select(sidx)
	_syncing_skirmish_teams = false
	_sync_skirmish_roster()


func _on_skirmish_players_changed() -> void:
	if _syncing_skirmish_teams:
		return
	if _current_team_mode_key != "ffa" and _current_team_mode_key != "diplomacy" and _current_team_mode_key != "custom":
		_current_team_mode_key = "custom"
		if _team_mode_opt != null:
			_syncing_skirmish_teams = true
			_team_mode_opt.select(TEAM_PRESETS.size() - 1)
			_syncing_skirmish_teams = false
	_sync_skirmish_roster()


func _on_roster_team_changed() -> void:
	if _syncing_skirmish_teams:
		return
	_current_team_mode_key = "custom"
	if _team_mode_opt != null:
		_syncing_skirmish_teams = true
		_team_mode_opt.select(TEAM_PRESETS.size() - 1)
		_syncing_skirmish_teams = false
	_validate_skirmish_teams()


func _sync_skirmish_roster() -> void:
	var pc := _players_opt.get_selected_id() if _players_opt != null else 2
	var is_dip := (_current_team_mode_key == "diplomacy")
	for sidx in range(_roster_rows.size()):
		var rdict: Dictionary = _roster_rows[sidx]
		var rrow: Control = rdict["row"]
		var t_opt: OptionButton = rdict["team"]
		rrow.visible = (sidx < pc)
		t_opt.disabled = is_dip
		if is_dip:
			t_opt.select(sidx)
	_validate_skirmish_teams()


func _validate_skirmish_teams() -> bool:
	var pc := _players_opt.get_selected_id() if _players_opt != null else 2
	var is_dip := (_current_team_mode_key == "diplomacy")
	if is_dip:
		if _team_warn_lbl != null:
			_team_warn_lbl.visible = false
		if _skirmish_cta != null:
			_skirmish_cta.disabled = false
		return true
	var distinct := {}
	for sidx in range(mini(pc, _roster_rows.size())):
		var t_opt: OptionButton = _roster_rows[sidx]["team"]
		distinct[t_opt.get_selected_id()] = true
	var ok := distinct.size() >= 2
	if _team_warn_lbl != null:
		_team_warn_lbl.visible = not ok
	if _skirmish_cta != null:
		_skirmish_cta.disabled = not ok
	return ok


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
		gs.diplomacy_mode = bool(init_dict.get("diplomacy_mode", false))
		var ta: Variant = init_dict.get("team_alliances", PackedInt32Array())
		if ta is PackedInt32Array:
			gs.team_alliances = ta as PackedInt32Array
		elif ta is Array:
			var tap := PackedInt32Array()
			for v in (ta as Array):
				tap.append(int(v))
			gs.team_alliances = tap
		else:
			gs.team_alliances = PackedInt32Array()
		var slot_civs: Variant = init_dict.get("slot_civs", [])
		var my_team: int = int(init_dict.get("your_team", 0))
		if slot_civs is PackedStringArray:
			gs.slot_civs = slot_civs as PackedStringArray
			if my_team >= 0 and my_team < (slot_civs as PackedStringArray).size():
				gs.player_civ = str((slot_civs as PackedStringArray)[my_team])
		elif slot_civs is Array:
			var scp := PackedStringArray()
			for v in (slot_civs as Array):
				scp.append(str(v))
			gs.slot_civs = scp
			if my_team >= 0 and my_team < scp.size():
				gs.player_civ = str(scp[my_team])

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
		if not bool(gs.get("seed_explicit")):
			if gs.has_method("randomize_seed"):
				gs.randomize_seed()
			else:
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				gs.seed = rng.randi_range(1000, 9999999)
		if mode_name == "training":
			gs.difficulty = "easy"
			gs.player_count = 2
			gs.reveal_map = true
			gs.diplomacy_mode = false
			gs.team_alliances = PackedInt32Array()
			gs.slot_civs = PackedStringArray()
		elif mode_name == "tutorial":
			gs.player_civ = "oda"
			gs.difficulty = "easy"
			gs.player_count = 2
			gs.reveal_map = false
			gs.seed = 202607
			gs.seed_explicit = true
			gs.diplomacy_mode = false
			gs.team_alliances = PackedInt32Array()
			gs.slot_civs = PackedStringArray()
		else:
			if not _validate_skirmish_teams():
				return
			var diffs := ["easy", "normal", "hard"]
			gs.difficulty = diffs[clampi(_diff_opt.selected if _diff_opt != null else 1, 0, 2)]
			gs.player_count = _players_opt.get_selected_id() if _players_opt != null else 2
			gs.reveal_map = _reveal_check.button_pressed if _reveal_check != null else false
			gs.diplomacy_mode = (_current_team_mode_key == "diplomacy")
			var sc := PackedStringArray()
			var ta := PackedInt32Array()
			for sidx in range(6):
				if sidx < _roster_rows.size():
					var c_opt: OptionButton = _roster_rows[sidx]["civ"]
					var t_opt: OptionButton = _roster_rows[sidx]["team"]
					var ci := clampi(c_opt.get_selected_id(), 0, CLAN_DEFS.size() - 1)
					var ckey := _selected_civ if sidx == 0 else str(CLAN_DEFS[ci]["key"])
					sc.append(ckey)
					ta.append(sidx if gs.diplomacy_mode else clampi(t_opt.get_selected_id(), 0, 5))
				else:
					sc.append(_selected_civ if sidx == 0 else str(CLAN_DEFS[sidx % CLAN_DEFS.size()]["key"]))
					ta.append(sidx)
			gs.slot_civs = sc
			gs.team_alliances = ta

	get_tree().change_scene_to_file("res://scenes/main_battlefield.tscn")


func _build_language_quick_toggle() -> void:
	if _ui_layer == null:
		return
	var pill := PanelContainer.new()
	pill.name = "LangQuickPill"
	pill.anchor_left = 1.0
	pill.anchor_right = 1.0
	pill.anchor_top = 0.0
	pill.anchor_bottom = 0.0
	pill.offset_left = -142.0
	pill.offset_right = -24.0
	pill.offset_top = 22.0
	pill.offset_bottom = 58.0
	pill.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(6, 4, Color(1.0, 1.0, 1.0, 0.90)))
	_ui_layer.add_child(pill)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 6)
	pill.add_child(hb)

	for code in ["ru", "en"]:
		var b := Button.new()
		b.name = "BtnLang_" + code
		b.text = code.to_upper()
		b.set_meta("_loc_skip", true)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(48.0, 26.0)
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void:
			_play_click()
			var gs := get_node_or_null("/root/GameSettings")
			if gs != null and gs.has_method("set_language"):
				gs.set_language(code)
		)
		hb.add_child(b)
	_refresh_lang_pill()


func _refresh_lang_pill() -> void:
	if _ui_layer == null:
		return
	var pill := _ui_layer.get_node_or_null("LangQuickPill")
	if pill == null:
		return
	var cur: String = Loc.lang()
	for code: String in ["ru", "en"]:
		var b := pill.find_child("BtnLang_" + code, true, false) as Button
		if b != null:
			var active: bool = (cur == code)
			JapaneseUiTheme.apply_urushi_button(b, JapaneseUiTheme.COL_GOLD_BRIGHT if active else Color(0.75, 0.72, 0.66), 6, 2, active, false)


func _on_language_changed(_lang: String) -> void:
	_refresh_lang_pill()
	_refresh_clan_visuals()
	Loc.apply_to_tree(self)
	if _mp_lobby != null and is_instance_valid(_mp_lobby):
		Loc.apply_to_tree(_mp_lobby)
	if _settings_modal != null and is_instance_valid(_settings_modal):
		Loc.apply_to_tree(_settings_modal)


func _on_graphics_preset_changed(_idx: int) -> void:
	_apply_preset()


func _apply_preset() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	gs.apply_to_scene(get_viewport(), null, null, null, null, null)


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)


# =============================================================================
# 5. Lightweight Painted 2D Atmosphere Overlays (Sunbeams + 24 Sakura Petals)
# =============================================================================

class _SunbeamPulseOverlay extends Control:
	var _t: float = 0.0

	func _ready() -> void:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat

	func advance(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 10.0 or h <= 10.0:
			return
		# 3 gentle diagonal sunlit rays breathing across upper-right Miyazaki sky
		var rays := [
			[0.98, -0.06, 0.56, 0.58, 0.075, 0.0],
			[0.86, -0.08, 0.44, 0.50, 0.060, 1.8],
			[1.04,  0.10, 0.64, 0.68, 0.055, 3.4],
		]
		for r in rays:
			var pulse := 0.55 + 0.45 * sin(_t * 0.65 + float(r[5]))
			var alpha := float(r[4]) * pulse
			var p0 := Vector2(w * float(r[0]), h * float(r[1]))
			var p1 := Vector2(w * float(r[2]), h * float(r[3]))
			var perp := (p1 - p0).normalized().orthogonal()
			var w0 := w * 0.032
			var w1 := w * 0.105
			var poly := PackedVector2Array([
				p0 - perp * w0, p0 + perp * w0,
				p1 + perp * w1, p1 - perp * w1,
			])
			var c_top := Color(1.0, 0.92, 0.70, alpha)
			var c_bot := Color(1.0, 0.90, 0.64, 0.0)
			draw_polygon(poly, PackedColorArray([c_top, c_top, c_bot, c_bot]))


class _SakuraPetalsOverlay extends Control:
	var _petals: Array[Dictionary] = []
	var _t: float = 0.0
	var _offset: Vector2 = Vector2.ZERO

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 202604
		for _i in range(24):
			_petals.append({
				"u": rng.randf(),
				"v": rng.randf(),
				"vx": rng.randf_range(-0.048, -0.020),
				"vy": rng.randf_range(0.018, 0.044),
				"sz": rng.randf_range(5.5, 11.5),
				"rot": rng.randf() * TAU,
				"rspd": rng.randf_range(-1.6, 1.6),
				"phase": rng.randf() * TAU,
				"alpha": rng.randf_range(0.55, 0.88),
				"tint": Color(1.0, rng.randf_range(0.80, 0.90), rng.randf_range(0.85, 0.94), 1.0),
			})

	func advance(dt: float, parallax_offset: Vector2) -> void:
		_t += dt
		_offset = parallax_offset
		for p in _petals:
			var ph: float = float(p["phase"])
			p["u"] = float(p["u"]) + (float(p["vx"]) + sin(_t * 0.9 + ph) * 0.008) * dt
			p["v"] = float(p["v"]) + (float(p["vy"]) + cos(_t * 1.1 + ph) * 0.006) * dt
			p["rot"] = float(p["rot"]) + float(p["rspd"]) * dt
			if float(p["u"]) < -0.05:
				p["u"] = 1.05
			if float(p["v"]) > 1.06:
				p["v"] = -0.05
				p["u"] = fmod(float(p["u"]) + 0.37, 1.0)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 10.0 or h <= 10.0:
			return
		for p in _petals:
			var pos := Vector2(float(p["u"]) * w, float(p["v"]) * h) + _offset
			var sz: float = float(p["sz"])
			var rot: float = float(p["rot"])
			var flip := 0.45 + 0.55 * absf(sin(_t * 1.7 + float(p["phase"])))
			var col: Color = p["tint"] as Color
			col.a = float(p["alpha"])

			# Graceful notched sakura petal silhouette
			var ca := cos(rot)
			var sa := sin(rot)
			var pts_local := [
				Vector2(0.0, -sz * 0.72),
				Vector2(sz * 0.58 * flip, -sz * 0.34),
				Vector2(sz * 0.48 * flip, sz * 0.44),
				Vector2(0.0, sz * 0.78),
				Vector2(-sz * 0.48 * flip, sz * 0.44),
				Vector2(-sz * 0.58 * flip, -sz * 0.34),
				Vector2(0.0, -sz * 0.46),
			]
			var poly := PackedVector2Array()
			for lp in pts_local:
				poly.append(pos + Vector2(lp.x * ca - lp.y * sa, lp.x * sa + lp.y * ca))
			draw_colored_polygon(poly, col)
