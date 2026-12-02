extends Control
class_name SettingsModal

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Edo Lacquer Pause & 4K Graphics Modal
# Switchable live from Main Menu and in-game battlefield ([Esc]).
# Supports all 4 TZ 6.2 presets (Low / Medium / High / Ultra 4K), FSR 2.2,
# Sobel Ink toggle, Master/SFX Volume, Mute, Reveal Map, and Return to Menu.
# =============================================================================

signal closed()
signal return_to_menu_requested()
signal restart_requested()
signal reveal_map_toggled(revealed: bool)

var _in_match: bool = false
var _card: PanelContainer
var _preset_opt: OptionButton
var _preset_desc: Label
var _ink_check: CheckBox
var _rtx_gi_check: CheckBox
var _fsr2_check: CheckBox
var _master_slider: HSlider
var _sfx_slider: HSlider
var _mute_check: CheckBox
var _reveal_check: CheckBox


func _init(in_match: bool = false) -> void:
	_in_match = in_match


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.024, 0.045, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(586.0, 0.0)
	_card.add_theme_stylebox_override(
		"panel",
		JapaneseUiTheme.make_urushi_panel(28, 22, Color(1.0, 1.0, 1.0, 0.98))
	)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_card.add_child(vbox)

	# Header flanked by vermilion Hanko wax seals
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	vbox.add_child(head)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(38.0, 38.0), -5.0))

	var title := Label.new()
	title.text = "設定 · НАСТРОЙКИ И ПАУЗА" if _in_match else "設定 · НАСТРОЙКИ 4K ГРАФИКИ И ЗВУКА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", JapaneseUiTheme.COL_GOLD_BRIGHT)
	head.add_child(title)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(38.0, 38.0), 5.0))

	vbox.add_child(JapaneseUiTheme.make_brush_divider(9.0, Color(1.0, 0.90, 0.58, 0.90)))

	# Graphics Preset Row
	var p_lbl := Label.new()
	p_lbl.text = "Пресет графики (TZ 6.2 · Forward+ Vulkan / FSR 2.2):"
	p_lbl.add_theme_font_size_override("font_size", 14)
	p_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_HEADING)
	vbox.add_child(p_lbl)

	_preset_opt = OptionButton.new()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		for spec in gs.PRESET_SPECS:
			_preset_opt.add_item(str(spec["name_ru"]), int(spec["index"]))
	_preset_opt.item_selected.connect(_on_preset_selected)
	JapaneseUiTheme.apply_urushi_button(_preset_opt, Color.WHITE, 12, 7, false, false)
	vbox.add_child(_preset_opt)

	_preset_desc = Label.new()
	_preset_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_desc.add_theme_font_size_override("font_size", 13)
	_preset_desc.add_theme_color_override("font_color", Color(0.80, 0.85, 0.92))
	vbox.add_child(_preset_desc)

	_ink_check = CheckBox.new()
	_ink_check.text = "Контурная обводка Суми-э (Sobel Ink Post-Process)"
	_ink_check.add_theme_font_size_override("font_size", 13)
	_ink_check.add_theme_color_override("font_color", JapaneseUiTheme.COL_IVORY)
	_ink_check.toggled.connect(_on_ink_toggled)
	vbox.add_child(_ink_check)

	_rtx_gi_check = CheckBox.new()
	_rtx_gi_check.text = "Лучи света, GI и отражения (SDFGI + God Rays + SSR)"
	_rtx_gi_check.add_theme_font_size_override("font_size", 13)
	_rtx_gi_check.add_theme_color_override("font_color", JapaneseUiTheme.COL_GOLD_BRIGHT)
	_rtx_gi_check.toggled.connect(_on_rtx_gi_toggled)
	vbox.add_child(_rtx_gi_check)

	_fsr2_check = CheckBox.new()
	_fsr2_check.text = "Апскейлинг AMD FSR 2.2 (аналог DLSS для 4K)"
	_fsr2_check.add_theme_font_size_override("font_size", 13)
	_fsr2_check.add_theme_color_override("font_color", JapaneseUiTheme.COL_GOLD_BRIGHT)
	_fsr2_check.toggled.connect(_on_fsr2_toggled)
	vbox.add_child(_fsr2_check)

	# Audio Controls
	vbox.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.92, 0.78, 0.44, 0.68)))

	var m_row := HBoxContainer.new()
	m_row.add_theme_constant_override("separation", 10)
	var m_lbl := Label.new()
	m_lbl.text = "Общая громкость:"
	m_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	m_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_IVORY)
	m_row.add_child(m_lbl)
	_master_slider = HSlider.new()
	_master_slider.min_value = 0.0
	_master_slider.max_value = 1.0
	_master_slider.step = 0.02
	_master_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_master_slider.value_changed.connect(_on_audio_changed)
	m_row.add_child(_master_slider)
	vbox.add_child(m_row)

	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 10)
	var s_lbl := Label.new()
	s_lbl.text = "Громкость эффектов:"
	s_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	s_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_IVORY)
	s_row.add_child(s_lbl)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 1.0
	_sfx_slider.step = 0.02
	_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_slider.value_changed.connect(_on_audio_changed)
	s_row.add_child(_sfx_slider)
	vbox.add_child(s_row)

	_mute_check = CheckBox.new()
	_mute_check.text = "Выключить звук (Mute)"
	_mute_check.add_theme_color_override("font_color", JapaneseUiTheme.COL_IVORY)
	_mute_check.toggled.connect(_on_mute_toggled)
	vbox.add_child(_mute_check)

	if _in_match:
		_reveal_check = CheckBox.new()
		_reveal_check.text = "Открыть всю карту (Отключить Туман войны)"
		_reveal_check.add_theme_color_override("font_color", JapaneseUiTheme.COL_IVORY)
		_reveal_check.toggled.connect(func(on: bool) -> void: reveal_map_toggled.emit(on))
		vbox.add_child(_reveal_check)

	vbox.add_child(JapaneseUiTheme.make_brush_divider(7.0, Color(0.92, 0.78, 0.44, 0.68)))

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	var resume_btn := _make_button("Продолжить" if _in_match else "Закрыть", false, Color(0.84, 1.08, 0.90))
	resume_btn.pressed.connect(close_modal)
	btn_row.add_child(resume_btn)

	if _in_match:
		var restart_btn := _make_button("Заново", false, Color(1.08, 0.96, 0.76))
		restart_btn.pressed.connect(func() -> void:
			close_modal()
			restart_requested.emit()
		)
		btn_row.add_child(restart_btn)

		var menu_btn := _make_button("В Главное Меню", true, Color.WHITE)
		menu_btn.pressed.connect(func() -> void:
			close_modal()
			return_to_menu_requested.emit()
		)
		btn_row.add_child(menu_btn)

	sync_from_settings()


func open_modal() -> void:
	sync_from_settings()
	visible = true
	if _card != null and is_inside_tree():
		_card.call_deferred("set", "pivot_offset", _card.size * 0.5)
		_card.scale = Vector2(0.94, 0.94)
		_card.modulate.a = 0.0
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_card, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func close_modal() -> void:
	visible = false
	closed.emit()


func sync_from_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	if _preset_opt != null:
		_preset_opt.clear()
		for spec in gs.PRESET_SPECS:
			_preset_opt.add_item(str(spec["name_ru"]), int(spec["index"]))
		_preset_opt.select(int(gs.graphics_preset))
		_update_preset_desc(int(gs.graphics_preset))
	if _ink_check != null:
		_ink_check.set_pressed_no_signal(bool(gs.sobel_ink_user_enabled))
	if _rtx_gi_check != null:
		var rtx_on: Variant = gs.get("rtx_gi_user_enabled")
		_rtx_gi_check.set_pressed_no_signal(true if rtx_on == null else bool(rtx_on))
	if _fsr2_check != null:
		var fsr_on: Variant = gs.get("fsr2_upscale_user_enabled")
		_fsr2_check.set_pressed_no_signal(true if fsr_on == null else bool(fsr_on))
	if _master_slider != null:
		_master_slider.set_value_no_signal(float(gs.master_volume))
	if _sfx_slider != null:
		_sfx_slider.set_value_no_signal(float(gs.sfx_volume))
	if _mute_check != null:
		_mute_check.set_pressed_no_signal(bool(gs.muted))
	if _reveal_check != null:
		_reveal_check.set_pressed_no_signal(bool(gs.reveal_map))


func _on_preset_selected(idx: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_graphics_preset(idx)
	_update_preset_desc(idx)


func _update_preset_desc(idx: int) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null or _preset_desc == null:
		return
	var sp: Dictionary = gs.get_preset_spec(idx)
	var rtx_u: Variant = gs.get("rtx_gi_user_enabled")
	var rtx_ok: bool = true if rtx_u == null else bool(rtx_u)
	var fsr_u: Variant = gs.get("fsr2_upscale_user_enabled")
	var fsr_ok: bool = true if fsr_u == null else bool(fsr_u)
	var eff_scale: float = float(sp["scaling_scale"]) if fsr_ok else 1.0
	var eff_sdfgi: bool = bool(sp["sdfgi"]) and rtx_ok
	var eff_ssr: bool = bool(sp.get("ssr", false)) and rtx_ok
	_preset_desc.text = "FSR 2.2: %s (%.2fx) | Тени: %dpx | SDFGI: %s | SSR: %s | Туман: %s | Сакура: %d" % [
		"ВКЛ" if fsr_ok else "ВЫКЛ (Native)",
		eff_scale,
		int(sp["shadow_size"]),
		"ВКЛ" if eff_sdfgi else "ВЫКЛ",
		"ВКЛ" if eff_ssr else "ВЫКЛ",
		"ВКЛ" if bool(sp["volumetric_fog"]) else "ВЫКЛ",
		int(sp["sakura_count"]),
	]


func _on_ink_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_sobel_ink_enabled"):
		gs.set_sobel_ink_enabled(on)


func _on_rtx_gi_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_rtx_gi_enabled"):
		gs.set_rtx_gi_enabled(on)
	if gs != null:
		_update_preset_desc(int(gs.graphics_preset))


func _on_fsr2_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("set_fsr2_upscale_enabled"):
		gs.set_fsr2_upscale_enabled(on)
	if gs != null:
		_update_preset_desc(int(gs.graphics_preset))


func _on_audio_changed(_val: float) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_audio_settings(_master_slider.value, _sfx_slider.value, _mute_check.button_pressed)


func _on_mute_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_audio_settings(_master_slider.value, _sfx_slider.value, on)


func _make_button(label: String, is_hanko: bool, tint: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(158.0, 44.0)
	b.add_theme_font_size_override("font_size", 15)
	if is_hanko:
		JapaneseUiTheme.apply_hanko_button(b, 14, 6, tint, true)
	else:
		JapaneseUiTheme.apply_urushi_button(b, tint, 14, 6, false, true)
	return b
