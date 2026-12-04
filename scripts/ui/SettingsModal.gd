extends Control
class_name SettingsModal

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Dead-Centered Edo Pause & Settings Scrolls
# - In-match [Esc] / Меню opens a clean, dead-centered Pause Menu (Пауза) first.
# - Clicking Настройки transitions cleanly to the Settings Scroll (Настройки).
# - Zero parenthetical clutter or developer jargon anywhere in the UI.
# - Fade-only centered reveal (never animates scale on CenterContainer children!).
# =============================================================================

signal closed()
signal return_to_menu_requested()
signal restart_requested()
signal reveal_map_toggled(revealed: bool)
signal perf_overlay_toggled(enabled: bool)
signal hud_height_changed(height_px: float)

var _in_match: bool = false
var _active_view: String = "settings" # "pause" | "settings"

var _backdrop: ColorRect
var _pause_card: PanelContainer
var _settings_card: PanelContainer
var _pause_title_lbl: Label
var _pause_restart_btn: Button

# Settings controls
var _preset_opt: OptionButton
var _lang_opt: OptionButton
var _ink_check: CheckBox
var _rtx_gi_check: CheckBox
var _fsr2_check: CheckBox
var _sdfgi_check: CheckBox
var _perf_check: CheckBox

var _master_slider: HSlider
var _master_val_lbl: Label
var _bgm_slider: HSlider
var _bgm_val_lbl: Label
var _sfx_slider: HSlider
var _sfx_val_lbl: Label
var _mute_check: CheckBox

var _hud_h_slider: HSlider
var _hud_h_val_lbl: Label
var _reveal_check: CheckBox

# Safe local persistence fallbacks (synced seamlessly with GameSettings)
var _local_music_vol: float = 0.55
var _local_sdfgi_on: bool = false
var _local_perf_on: bool = false
var _local_hud_h: float = 196.0


func _init(in_match: bool = false) -> void:
	_in_match = in_match
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = JapaneseUiTheme.create_master_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.025, 0.022, 0.038, 0.76)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.name = "DeadCenterWrapper"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_build_pause_card(center)
	_build_settings_card(center)
	sync_from_settings()

	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_full_viewport_rect):
		vp.size_changed.connect(_sync_full_viewport_rect)
	_sync_full_viewport_rect()

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("language_changed") and not gs.is_connected("language_changed", _on_gs_language_changed):
		gs.connect("language_changed", _on_gs_language_changed)


func _on_gs_language_changed(_lang: String) -> void:
	if _hud_h_val_lbl != null:
		_hud_h_val_lbl.text = Loc.t("%d пикс.", "%d px") % int(round(_local_hud_h))
	_refresh_mp_pause_controls()
	Loc.apply_to_tree(self)


func _sync_full_viewport_rect() -> void:
	var vp := get_viewport()
	if vp != null:
		var sz := vp.get_visible_rect().size
		if sz.x > 10.0 and sz.y > 10.0:
			anchor_left = 0.0
			anchor_top = 0.0
			anchor_right = 0.0
			anchor_bottom = 0.0
			position = Vector2.ZERO
			size = sz
			return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _in_match and _active_view == "settings":
				_show_view("pause")
			else:
				close_modal()
			get_viewport().set_input_as_handled()


# =============================================================================
# 1. Public Modal API (Dead-Centered, Zero Scale Pivot Shift)
# =============================================================================

func open_modal() -> void:
	if _in_match:
		open_pause_menu()
	else:
		open_settings()


func open_pause_menu() -> void:
	_sync_full_viewport_rect()
	sync_from_settings()
	visible = true
	_show_view("pause")


func open_settings() -> void:
	_sync_full_viewport_rect()
	sync_from_settings()
	visible = true
	_show_view("settings")


func close_modal() -> void:
	visible = false
	closed.emit()


func set_hud_height_external(height_px: float) -> void:
	_local_hud_h = clampf(height_px, 124.0, 320.0)
	if _hud_h_slider != null:
		_hud_h_slider.set_value_no_signal(_local_hud_h)
	if _hud_h_val_lbl != null:
		_hud_h_val_lbl.text = Loc.t("%d пикс.", "%d px") % int(round(_local_hud_h))


func set_perf_overlay_external(enabled: bool) -> void:
	_local_perf_on = enabled
	if _perf_check != null:
		_perf_check.set_pressed_no_signal(enabled)


func _show_view(view_name: String) -> void:
	_active_view = view_name
	var is_pause := (view_name == "pause") and _in_match
	if _pause_card != null:
		_pause_card.visible = is_pause
	if _settings_card != null:
		_settings_card.visible = not is_pause
	var target: Control = _pause_card if is_pause else _settings_card
	JapaneseUiTheme.reveal_modal_centered(target, 0.16)


# =============================================================================
# 2. Dead-Centered Edo Pause Scroll (Пауза)
# =============================================================================

func _build_pause_card(parent: Control) -> void:
	_pause_card = PanelContainer.new()
	_pause_card.name = "PauseScrollCard"
	_pause_card.custom_minimum_size = Vector2(430.0, 0.0)
	_pause_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_card.visible = false
	_pause_card.add_theme_stylebox_override(
		"panel",
		JapaneseUiTheme.make_urushi_panel(32, 26, Color(1.0, 1.0, 1.0, 0.98))
	)
	parent.add_child(_pause_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_pause_card.add_child(vb)

	# Header
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(40.0, 40.0), -6.0))

	var title_v := VBoxContainer.new()
	title_v.alignment = BoxContainer.ALIGNMENT_CENTER
	title_v.add_theme_constant_override("separation", 0)
	head.add_child(title_v)

	var kanji := Label.new()
	kanji.text = "休止"
	kanji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		kanji.add_theme_font_override("font", kf)
	kanji.add_theme_font_size_override("font_size", 15)
	kanji.add_theme_color_override("font_color", JapaneseUiTheme.COL_GOLD_LINE)
	title_v.add_child(kanji)

	var title := Label.new()
	title.text = "Пауза"
	title.set_meta("_loc_dynamic", true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_display_label(title, 28, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	title_v.add_child(title)
	_pause_title_lbl = title

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(40.0, 40.0), 6.0))

	vb.add_child(JapaneseUiTheme.make_brush_divider(10.0, Color(1.0, 0.90, 0.56, 0.90)))

	# 4 Clean, Generous Pause Actions
	var resume_btn := _make_pause_btn("Продолжить", true)
	resume_btn.pressed.connect(func() -> void:
		_play_click()
		close_modal()
	)
	vb.add_child(resume_btn)

	var settings_btn := _make_pause_btn("Настройки", false)
	settings_btn.pressed.connect(func() -> void:
		_play_click()
		_show_view("settings")
	)
	vb.add_child(settings_btn)

	var restart_btn := _make_pause_btn("Заново", false)
	restart_btn.pressed.connect(func() -> void:
		_play_click()
		close_modal()
		restart_requested.emit()
	)
	vb.add_child(restart_btn)
	_pause_restart_btn = restart_btn

	var menu_btn := _make_pause_btn("В главное меню", false, Color(1.0, 0.84, 0.80))
	menu_btn.pressed.connect(func() -> void:
		_play_click()
		close_modal()
		return_to_menu_requested.emit()
	)
	vb.add_child(menu_btn)


func _make_pause_btn(label: String, is_primary: bool, tint: Color = Color.WHITE) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(320.0, 52.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18 if is_primary else 17)
	if is_primary:
		JapaneseUiTheme.apply_hanko_button(b, 18, 8, tint, true)
	else:
		JapaneseUiTheme.apply_urushi_button(b, tint, 18, 8, false, true)
	return b


# =============================================================================
# 3. Dead-Centered Edo Settings Scroll (Настройки)
# =============================================================================

func _build_settings_card(parent: Control) -> void:
	_settings_card = PanelContainer.new()
	_settings_card.name = "SettingsScrollCard"
	_settings_card.custom_minimum_size = Vector2(640.0, 0.0)
	_settings_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_card.visible = false
	_settings_card.add_theme_stylebox_override(
		"panel",
		JapaneseUiTheme.make_urushi_panel(30, 22, Color(1.0, 1.0, 1.0, 0.98))
	)
	parent.add_child(_settings_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_settings_card.add_child(vb)

	# Header
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(38.0, 38.0), -5.0))

	var title := Label.new()
	title.text = "Настройки"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(title, 26, JapaneseUiTheme.COL_GOLD_BRIGHT, true)
	head.add_child(title)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(38.0, 38.0), 5.0))

	vb.add_child(JapaneseUiTheme.make_brush_divider(9.0, Color(1.0, 0.90, 0.58, 0.88)))

	# --- Section 1: Graphics ---
	vb.add_child(_make_section_heading("Графика"))

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 14)
	vb.add_child(p_row)

	var p_lbl := Label.new()
	p_lbl.text = "Качество графики"
	p_lbl.custom_minimum_size = Vector2(210.0, 0.0)
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(p_lbl, 15, JapaneseUiTheme.COL_HEADING)
	p_row.add_child(p_lbl)

	_preset_opt = OptionButton.new()
	_preset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_opt.custom_minimum_size = Vector2(0.0, 40.0)
	for i in range(JapaneseUiTheme.CLEAN_PRESET_NAMES.size()):
		_preset_opt.add_item(JapaneseUiTheme.CLEAN_PRESET_NAMES[i], i)
	_preset_opt.add_theme_font_size_override("font_size", 15)
	_preset_opt.item_selected.connect(_on_preset_selected)
	JapaneseUiTheme.apply_urushi_button(_preset_opt, Color.WHITE, 14, 6, false, false)
	p_row.add_child(_preset_opt)

	# 2-column clean checkbox grid for visual clarity
	var gfx_grid := GridContainer.new()
	gfx_grid.columns = 2
	gfx_grid.add_theme_constant_override("h_separation", 20)
	gfx_grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(gfx_grid)

	_ink_check = _make_check("Обводка кистью укиё-э")
	_ink_check.toggled.connect(_on_ink_toggled)
	gfx_grid.add_child(_ink_check)

	_rtx_gi_check = _make_check("Лучи солнца и отражения")
	_rtx_gi_check.toggled.connect(_on_rtx_gi_toggled)
	gfx_grid.add_child(_rtx_gi_check)

	_fsr2_check = _make_check("Масштабирование FSR 2.2")
	_fsr2_check.toggled.connect(_on_fsr2_toggled)
	gfx_grid.add_child(_fsr2_check)

	_sdfgi_check = _make_check("Экспериментальный GI")
	_sdfgi_check.toggled.connect(_on_sdfgi_toggled)
	gfx_grid.add_child(_sdfgi_check)

	_perf_check = _make_check("Показатели FPS")
	_perf_check.toggled.connect(_on_perf_toggled)
	gfx_grid.add_child(_perf_check)

	if _in_match:
		_reveal_check = _make_check("Открыть карту")
		_reveal_check.toggled.connect(func(on: bool) -> void: reveal_map_toggled.emit(on))
		gfx_grid.add_child(_reveal_check)

	# --- Section 2: Audio & Interface ---
	vb.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.92, 0.78, 0.44, 0.62)))
	vb.add_child(_make_section_heading("Звук и интерфейс"))

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 14)
	vb.add_child(lang_row)

	var lang_lbl := Label.new()
	lang_lbl.text = "Язык / Language"
	lang_lbl.custom_minimum_size = Vector2(210.0, 0.0)
	lang_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(lang_lbl, 15, JapaneseUiTheme.COL_HEADING)
	lang_row.add_child(lang_lbl)

	_lang_opt = OptionButton.new()
	_lang_opt.set_meta("_loc_skip", true)
	_lang_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lang_opt.custom_minimum_size = Vector2(0.0, 38.0)
	_lang_opt.add_item("Русский", 0)
	_lang_opt.add_item("English", 1)
	_lang_opt.add_theme_font_size_override("font_size", 15)
	_lang_opt.item_selected.connect(_on_lang_selected)
	JapaneseUiTheme.apply_urushi_button(_lang_opt, Color.WHITE, 14, 6, false, false)
	lang_row.add_child(_lang_opt)

	var master_pair := _make_slider_row(vb, "Общая громкость", 0.0, 1.0, 0.02, _on_audio_changed)
	_master_slider = master_pair["slider"] as HSlider
	_master_val_lbl = master_pair["val"] as Label

	var bgm_pair := _make_slider_row(vb, "Музыка", 0.0, 1.0, 0.02, _on_audio_changed)
	_bgm_slider = bgm_pair["slider"] as HSlider
	_bgm_val_lbl = bgm_pair["val"] as Label

	var sfx_pair := _make_slider_row(vb, "Звуки боя", 0.0, 1.0, 0.02, _on_audio_changed)
	_sfx_slider = sfx_pair["slider"] as HSlider
	_sfx_val_lbl = sfx_pair["val"] as Label

	var hud_pair := _make_slider_row(vb, "Высота нижней панели", 124.0, 320.0, 4.0, _on_hud_height_changed)
	_hud_h_slider = hud_pair["slider"] as HSlider
	_hud_h_val_lbl = hud_pair["val"] as Label

	_mute_check = _make_check("Без звука")
	_mute_check.toggled.connect(_on_mute_toggled)
	vb.add_child(_mute_check)

	# --- Diagnostics Footer (ONLY when opened from Main Menu — clean secondary row!) ---
	if not _in_match:
		vb.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.92, 0.78, 0.44, 0.56)))
		var diag_row := HBoxContainer.new()
		diag_row.add_theme_constant_override("separation", 12)
		vb.add_child(diag_row)

		var diag_lbl := Label.new()
		diag_lbl.text = "Диагностика:"
		diag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		JapaneseUiTheme.style_ui_bold_label(diag_lbl, 14, JapaneseUiTheme.COL_MUTED)
		diag_row.add_child(diag_lbl)

		var gallery_btn := _make_footer_btn("Галерея моделей", false, Vector2(176.0, 38.0))
		gallery_btn.pressed.connect(_on_open_model_gallery)
		diag_row.add_child(gallery_btn)

		var stress_btn := _make_footer_btn("Стресс-тест", false, Vector2(150.0, 38.0))
		stress_btn.pressed.connect(_on_launch_stress_test)
		diag_row.add_child(stress_btn)

		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diag_row.add_child(sp)

	# --- Bottom Action Row ---
	vb.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.92, 0.78, 0.44, 0.68)))

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	var back_btn := _make_footer_btn("← Назад", not _in_match, Vector2(178.0, 44.0))
	back_btn.pressed.connect(func() -> void:
		_play_click()
		if _in_match:
			_show_view("pause")
		else:
			close_modal()
	)
	btn_row.add_child(back_btn)

	if _in_match:
		var resume_btn := _make_footer_btn("Продолжить", true, Vector2(190.0, 44.0))
		resume_btn.pressed.connect(func() -> void:
			_play_click()
			close_modal()
		)
		btn_row.add_child(resume_btn)


func _make_section_heading(txt: String) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	JapaneseUiTheme.style_display_label(lbl, 17, JapaneseUiTheme.COL_GOLD_BRIGHT, false)
	return lbl


func _make_check(label_txt: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = label_txt
	cb.focus_mode = Control.FOCUS_NONE
	cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.add_theme_font_size_override("font_size", 15)
	cb.add_theme_color_override("font_color", JapaneseUiTheme.COL_HEADING)
	cb.add_theme_color_override("font_hover_color", JapaneseUiTheme.COL_GOLD_BRIGHT)
	return cb


func _make_slider_row(parent: Control, label_txt: String, min_v: float, max_v: float, step_v: float, handler: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(210.0, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_IVORY)
	row.add_child(lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sl.value_changed.connect(handler)
	row.add_child(sl)

	var vl := Label.new()
	vl.custom_minimum_size = Vector2(74.0, 0.0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vl.set_meta("_loc_dynamic", true)
	JapaneseUiTheme.style_ui_bold_label(vl, 14, JapaneseUiTheme.COL_GOLD_BRIGHT)
	row.add_child(vl)
	return { "slider": sl, "val": vl }


func _make_footer_btn(label: String, is_hanko: bool, min_sz: Vector2) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", 15)
	if is_hanko:
		JapaneseUiTheme.apply_hanko_button(b, 16, 6, Color.WHITE, true)
	else:
		JapaneseUiTheme.apply_urushi_button(b, Color.WHITE, 14, 6, false, true)
	return b


# =============================================================================
# 4. Safe Bidirectional Sync with GameSettings
# =============================================================================

func _refresh_mp_pause_controls() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	var in_mp: bool = nm != null and nm.has_method("is_in_game") and nm.is_in_game()
	var is_client: bool = nm != null and nm.has_method("is_net_client") and nm.is_net_client()
	if _pause_title_lbl != null:
		_pause_title_lbl.text = Loc.t("Меню", "Menu") if in_mp else Loc.t("Пауза", "Pause")
	if _pause_restart_btn != null:
		_pause_restart_btn.visible = not in_mp
	if _reveal_check != null:
		_reveal_check.visible = _in_match and not is_client


func sync_from_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return

	if _preset_opt != null:
		var p_idx: int = clampi(int(gs.graphics_preset), 0, JapaneseUiTheme.CLEAN_PRESET_NAMES.size() - 1)
		_preset_opt.select(p_idx)

	if _ink_check != null:
		_ink_check.set_pressed_no_signal(bool(gs.sobel_ink_user_enabled))

	if _rtx_gi_check != null:
		var rtx_v: Variant = gs.get("rtx_gi_user_enabled")
		_rtx_gi_check.set_pressed_no_signal(true if rtx_v == null else bool(rtx_v))

	if _fsr2_check != null:
		var fsr_v: Variant = gs.get("fsr2_upscale_user_enabled")
		_fsr2_check.set_pressed_no_signal(false if fsr_v == null else bool(fsr_v))

	if _sdfgi_check != null:
		var sdf_v: Variant = gs.get("sdfgi_experimental_user_enabled")
		if sdf_v == null:
			sdf_v = gs.get("sdfgi_user_enabled")
		if sdf_v == null and Engine.has_meta("knk_sdfgi_on"):
			sdf_v = Engine.get_meta("knk_sdfgi_on")
		_local_sdfgi_on = false if sdf_v == null else bool(sdf_v)
		_sdfgi_check.set_pressed_no_signal(_local_sdfgi_on)

	if _perf_check != null:
		var perf_v: Variant = gs.get("show_perf_overlay")
		if perf_v == null and Engine.has_meta("knk_show_perf"):
			perf_v = Engine.get_meta("knk_show_perf")
		_local_perf_on = false if perf_v == null else bool(perf_v)
		_perf_check.set_pressed_no_signal(_local_perf_on)

	if _master_slider != null:
		_master_slider.set_value_no_signal(float(gs.master_volume))
		_master_val_lbl.text = "%d%%" % int(round(float(gs.master_volume) * 100.0))

	if _bgm_slider != null:
		var mus_v: Variant = gs.get("music_volume")
		if mus_v == null:
			mus_v = gs.get("bgm_volume")
		if mus_v == null and Engine.has_meta("knk_music_volume"):
			mus_v = Engine.get_meta("knk_music_volume")
		_local_music_vol = 0.55 if mus_v == null else float(mus_v)
		_bgm_slider.set_value_no_signal(_local_music_vol)
		_bgm_val_lbl.text = "%d%%" % int(round(_local_music_vol * 100.0))

	if _sfx_slider != null:
		_sfx_slider.set_value_no_signal(float(gs.sfx_volume))
		_sfx_val_lbl.text = "%d%%" % int(round(float(gs.sfx_volume) * 100.0))

	if _hud_h_slider != null:
		var hh_v: Variant = gs.get("hud_bottom_height")
		if hh_v == null and Engine.has_meta("knk_hud_bottom_height"):
			hh_v = Engine.get_meta("knk_hud_bottom_height")
		_local_hud_h = clampf(196.0 if hh_v == null else float(hh_v), 124.0, 320.0)
		_hud_h_slider.set_value_no_signal(_local_hud_h)
		_hud_h_val_lbl.text = "%d пикс." % int(round(_local_hud_h))

	if _mute_check != null:
		_mute_check.set_pressed_no_signal(bool(gs.muted))

	if _reveal_check != null:
		_reveal_check.set_pressed_no_signal(bool(gs.reveal_map))

	if _lang_opt != null:
		_lang_opt.select(1 if gs.is_english() else 0)
	_refresh_mp_pause_controls()
	Loc.apply_to_tree(self)


func _on_lang_selected(idx: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_language"):
		gs.set_language("en" if idx == 1 else "ru")
	if _hud_h_val_lbl != null:
		_hud_h_val_lbl.text = Loc.t("%d пикс.", "%d px") % int(round(_local_hud_h))
	_refresh_mp_pause_controls()
	Loc.apply_to_tree(self)


func _on_preset_selected(idx: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_graphics_preset"):
		gs.set_graphics_preset(idx)


func _on_ink_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_sobel_ink_enabled"):
		gs.set_sobel_ink_enabled(on)


func _on_rtx_gi_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_rtx_gi_enabled"):
		gs.set_rtx_gi_enabled(on)


func _on_fsr2_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_fsr2_upscale_enabled"):
		gs.set_fsr2_upscale_enabled(on)


func _on_sdfgi_toggled(on: bool) -> void:
	_local_sdfgi_on = on
	Engine.set_meta("knk_sdfgi_on", on)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		if gs.has_method("set_sdfgi_experimental_enabled"):
			gs.call("set_sdfgi_experimental_enabled", on)
		elif gs.has_method("set_sdfgi_enabled"):
			gs.call("set_sdfgi_enabled", on)
		elif gs.get("sdfgi_experimental_user_enabled") != null:
			gs.set("sdfgi_experimental_user_enabled", on)
			if gs.has_signal("graphics_preset_changed"):
				gs.emit_signal("graphics_preset_changed", int(gs.graphics_preset))


func _on_perf_toggled(on: bool) -> void:
	_local_perf_on = on
	Engine.set_meta("knk_show_perf", on)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		if gs.has_method("set_show_perf_overlay"):
			gs.call("set_show_perf_overlay", on)
		elif gs.get("show_perf_overlay") != null:
			gs.set("show_perf_overlay", on)
	perf_overlay_toggled.emit(on)


func _on_hud_height_changed(val: float) -> void:
	_local_hud_h = clampf(val, 124.0, 320.0)
	if _hud_h_val_lbl != null:
		_hud_h_val_lbl.text = Loc.t("%d пикс.", "%d px") % int(round(_local_hud_h))
	Engine.set_meta("knk_hud_bottom_height", _local_hud_h)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		if gs.has_method("set_hud_bottom_height"):
			gs.call("set_hud_bottom_height", _local_hud_h)
		elif gs.get("hud_bottom_height") != null:
			gs.set("hud_bottom_height", _local_hud_h)
	hud_height_changed.emit(_local_hud_h)


func _on_audio_changed(_val: float) -> void:
	_apply_audio_settings(_mute_check.button_pressed if _mute_check != null else false)


func _on_mute_toggled(on: bool) -> void:
	_apply_audio_settings(on)


func _apply_audio_settings(is_muted: bool) -> void:
	var m_vol: float = _master_slider.value if _master_slider != null else 0.82
	var mus_vol: float = _bgm_slider.value if _bgm_slider != null else _local_music_vol
	var s_vol: float = _sfx_slider.value if _sfx_slider != null else 0.85

	if _master_val_lbl != null:
		_master_val_lbl.text = "%d%%" % int(round(m_vol * 100.0))
	if _bgm_val_lbl != null:
		_bgm_val_lbl.text = "%d%%" % int(round(mus_vol * 100.0))
	if _sfx_val_lbl != null:
		_sfx_val_lbl.text = "%d%%" % int(round(s_vol * 100.0))

	_local_music_vol = mus_vol
	Engine.set_meta("knk_music_volume", mus_vol)

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		# Always keep music_volume updated before emitting audio_settings_changed!
		if gs.get("music_volume") != null:
			gs.set("music_volume", mus_vol)
		var arity := 3
		for md in gs.get_method_list():
			if str(md.get("name", "")) == "set_audio_settings":
				arity = (md.get("args", []) as Array).size()
				break
		if arity >= 4:
			gs.call("set_audio_settings", m_vol, s_vol, is_muted, mus_vol)
		elif gs.has_method("set_audio_settings"):
			gs.call("set_audio_settings", m_vol, s_vol, is_muted)
		elif gs.has_signal("audio_settings_changed"):
			gs.emit_signal("audio_settings_changed")


func _on_open_model_gallery() -> void:
	_play_click()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.target_scene = "res://scenes/test_arena_4k.tscn"
	get_tree().change_scene_to_file("res://scenes/test_arena_4k.tscn")


func _on_launch_stress_test() -> void:
	_play_click()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("configure_stress_test"):
		gs.configure_stress_test()
	get_tree().change_scene_to_file("res://scenes/main_battlefield.tscn")


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)
