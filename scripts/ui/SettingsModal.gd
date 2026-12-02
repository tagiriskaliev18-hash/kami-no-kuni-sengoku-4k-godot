extends Control
class_name SettingsModal

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Pause & 4K Graphics Settings Modal
# Switchable live from Main Menu and in-game battlefield ([Esc]).
# Supports all 4 TZ 6.2 presets (Low / Medium / High / Ultra 4K), FSR 2.2,
# Sobel Ink toggle, Master/SFX Volume, Mute, Reveal Map, and Return to Menu.
# =============================================================================

signal closed()
signal return_to_menu_requested()
signal restart_requested()
signal reveal_map_toggled(revealed: bool)

var _in_match: bool = false
var _preset_opt: OptionButton
var _preset_desc: Label
var _ink_check: CheckBox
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
	dim.color = Color(0.04, 0.03, 0.07, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560.0, 0.0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.09, 0.14, 0.96)
	st.border_color = Color(0.88, 0.70, 0.30, 0.96)
	st.set_border_width_all(3)
	st.set_corner_radius_all(8)
	st.set_content_margin_all(22)
	card.add_theme_stylebox_override("panel", st)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "НАСТРОЙКИ · ПАУЗА" if _in_match else "НАСТРОЙКИ 4K ГРАФИКИ И ЗВУКА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.52))
	vbox.add_child(title)

	var sep1 := HSeparator.new()
	vbox.add_child(sep1)

	# Graphics Preset Row
	var p_lbl := Label.new()
	p_lbl.text = "Пресет графики (TZ 6.2 · Forward+ Vulkan / FSR 2.2):"
	p_lbl.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80))
	vbox.add_child(p_lbl)

	_preset_opt = OptionButton.new()
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		for spec in gs.PRESET_SPECS:
			_preset_opt.add_item(str(spec["name_ru"]), int(spec["index"]))
	_preset_opt.item_selected.connect(_on_preset_selected)
	vbox.add_child(_preset_opt)

	_preset_desc = Label.new()
	_preset_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_desc.add_theme_font_size_override("font_size", 13)
	_preset_desc.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))
	vbox.add_child(_preset_desc)

	_ink_check = CheckBox.new()
	_ink_check.text = "Контурная обводка Суми-э (Sobel Ink Post-Process)"
	_ink_check.toggled.connect(_on_ink_toggled)
	vbox.add_child(_ink_check)

	# Audio Controls
	var sep2 := HSeparator.new()
	vbox.add_child(sep2)

	var m_row := HBoxContainer.new()
	var m_lbl := Label.new()
	m_lbl.text = "Общая громкость:"
	m_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	m_row.add_child(m_lbl)
	_master_slider = HSlider.new()
	_master_slider.min_value = 0.0; _master_slider.max_value = 1.0; _master_slider.step = 0.02
	_master_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_master_slider.value_changed.connect(_on_audio_changed)
	m_row.add_child(_master_slider)
	vbox.add_child(m_row)

	var s_row := HBoxContainer.new()
	var s_lbl := Label.new()
	s_lbl.text = "Громкость эффектов:"
	s_lbl.custom_minimum_size = Vector2(180.0, 0.0)
	s_row.add_child(s_lbl)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0; _sfx_slider.max_value = 1.0; _sfx_slider.step = 0.02
	_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_slider.value_changed.connect(_on_audio_changed)
	s_row.add_child(_sfx_slider)
	vbox.add_child(s_row)

	_mute_check = CheckBox.new()
	_mute_check.text = "Выключить звук (Mute)"
	_mute_check.toggled.connect(_on_mute_toggled)
	vbox.add_child(_mute_check)

	if _in_match:
		_reveal_check = CheckBox.new()
		_reveal_check.text = "Открыть всю карту (Отключить Туман войны)"
		_reveal_check.toggled.connect(func(on: bool) -> void: reveal_map_toggled.emit(on))
		vbox.add_child(_reveal_check)

	var sep3 := HSeparator.new()
	vbox.add_child(sep3)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	var resume_btn := _make_button("Продолжить" if _in_match else "Закрыть", Color(0.18, 0.52, 0.34))
	resume_btn.pressed.connect(close_modal)
	btn_row.add_child(resume_btn)

	if _in_match:
		var restart_btn := _make_button("Заново", Color(0.54, 0.40, 0.14))
		restart_btn.pressed.connect(func() -> void:
			close_modal()
			restart_requested.emit()
		)
		btn_row.add_child(restart_btn)

		var menu_btn := _make_button("В Главное Меню", Color(0.68, 0.18, 0.16))
		menu_btn.pressed.connect(func() -> void:
			close_modal()
			return_to_menu_requested.emit()
		)
		btn_row.add_child(menu_btn)

	sync_from_settings()


func open_modal() -> void:
	sync_from_settings()
	visible = true


func close_modal() -> void:
	visible = false
	closed.emit()


func sync_from_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	if _preset_opt != null:
		_preset_opt.select(int(gs.graphics_preset))
		_update_preset_desc(int(gs.graphics_preset))
	if _ink_check != null:
		_ink_check.set_pressed_no_signal(bool(gs.sobel_ink_user_enabled))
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
	_preset_desc.text = "FSR/Scale: %.2fx | Тени: %dpx | SDFGI: %s | Туман: %s | Трава: %d%% | Сакура: %d лепестков" % [
		float(sp["scaling_scale"]),
		int(sp["shadow_size"]),
		"ВКЛ" if bool(sp["sdfgi"]) else "ВЫКЛ",
		"ВКЛ" if bool(sp["volumetric_fog"]) else "ВЫКЛ",
		int(round(float(sp["grass_ratio"]) * 100.0)),
		int(sp["sakura_count"]),
	]


func _on_ink_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_sobel_ink_enabled(on)


func _on_audio_changed(_val: float) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_audio_settings(_master_slider.value, _sfx_slider.value, _mute_check.button_pressed)


func _on_mute_toggled(on: bool) -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_audio_settings(_master_slider.value, _sfx_slider.value, on)


func _make_button(label: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(148.0, 42.0)
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = Color(0.95, 0.80, 0.38)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", st)
	var hov := st.duplicate() as StyleBoxFlat
	hov.bg_color = bg.lightened(0.14)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.99, 0.96, 0.88))
	return b
