extends Control
class_name MultiplayerLobbyModal

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Sengoku Sumi-Lacquer Multiplayer Lobby Modal
# Features:
#   - Auto-detected Radmin VPN (26.x.x.x) / Tailscale / LAN IP strip + 1-click Copy
#   - 2 Pre-Lobby Modes: Create Room (Host + UPnP) & Find / Join (Auto-Discovery + Direct IP)
#   - Active 5-Slot Sengoku Clan Lobby: Human/AI/Disabled cards, Clan dropdowns,
#     Ready badges, Live Ping (ms), "Убрать ИИ ботов", Difficulty, Reveal Map,
#     Live Lobby Chat, and "Начать бой!" launch button.
# =============================================================================

signal closed()
signal match_started(init_dict: Dictionary)

const DEFAULT_GAME_PORT := 28960
const MAX_LOBBY_SLOTS := 5

const CLAN_OPTIONS := [
	{"key": "oda",      "label": "織田 · Клан Ода",      "color": Color(0.84, 0.25, 0.20)},
	{"key": "takeda",   "label": "武田 · Клан Такэда",   "color": Color(0.88, 0.49, 0.18)},
	{"key": "tokugawa", "label": "徳川 · Клан Токугава", "color": Color(0.22, 0.45, 0.78)},
	{"key": "iga",      "label": "伊賀 · Клан Ига",      "color": Color(0.50, 0.28, 0.76)},
	{"key": "uesugi",   "label": "上杉 · Клан Уэсуги",   "color": Color(0.16, 0.58, 0.54)},
]

const TEAM_BAR_COLORS := [
	Color(0.22, 0.52, 0.90),
	Color(0.86, 0.24, 0.22),
	Color(0.24, 0.72, 0.44),
	Color(0.88, 0.64, 0.18),
	Color(0.62, 0.34, 0.84),
]

const COL_BG_LACQUER := Color(0.08, 0.065, 0.12, 0.97)
const COL_BG_SUBPANEL := Color(0.12, 0.095, 0.165, 0.95)
const COL_BG_SLOT := Color(0.14, 0.115, 0.19, 0.96)
const COL_GOLD := Color(0.90, 0.72, 0.32, 0.95)
const COL_GOLD_SOFT := Color(0.76, 0.60, 0.28, 0.72)
const COL_TEXT_WARM := Color(0.97, 0.93, 0.84)
const COL_TEXT_GOLD := Color(1.0, 0.88, 0.52)
const COL_TEXT_MUTED := Color(0.74, 0.76, 0.84)

var _nm: Node = null
var _nm_signals_connected: bool = false

# Top network strip widgets
var _net_badge_lbl: Label
var _net_ip_lbl: Label
var _copy_ip_btn: Button
var _upnp_lbl: Label
var _status_lbl: Label

# Mode switchers (Pre-lobby vs Active Room)
var _pre_lobby_root: VBoxContainer
var _active_lobby_root: VBoxContainer
var _tab_host_btn: Button
var _tab_join_btn: Button
var _host_pane: VBoxContainer
var _join_pane: VBoxContainer

# Host form widgets
var _host_room_edit: LineEdit
var _host_name_edit: LineEdit
var _host_port_spin: SpinBox
var _host_civ_opt: OptionButton
var _host_upnp_check: CheckBox

# Join form widgets
var _join_name_edit: LineEdit
var _join_civ_opt: OptionButton
var _join_ip_edit: LineEdit
var _rooms_list_box: VBoxContainer
var _rooms_empty_lbl: Label

# Active lobby room widgets
var _room_title_lbl: Label
var _room_role_lbl: Label
var _room_ping_lbl: Label
var _slot_cards: Array[Dictionary] = []
var _host_controls_box: HBoxContainer
var _players_opt: OptionButton
var _diff_opt: OptionButton
var _reveal_check: CheckBox
var _toggle_ai_btn: Button
var _ready_btn: Button
var _launch_btn: Button
var _chat_log: RichTextLabel
var _chat_input: LineEdit

var _copy_reset_timer: float = 0.0
var _primary_ip_cached: String = "127.0.0.1"
var _syncing_ui: bool = false
var _modal_card: PanelContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = JapaneseUiTheme.create_master_theme()
	visible = false
	_build_ui()
	_resolve_network_manager()
	_refresh_network_strip()
	_select_pre_tab(0)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_full_viewport_rect):
		vp.size_changed.connect(_sync_full_viewport_rect)
	_sync_full_viewport_rect()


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


func _process(delta: float) -> void:
	if _copy_reset_timer > 0.0:
		_copy_reset_timer -= delta
		if _copy_reset_timer <= 0.0 and _copy_ip_btn != null:
			_copy_ip_btn.text = "Копировать IP"


func set_network_manager(nm: Node) -> void:
	if _nm == nm:
		return
	_disconnect_nm_signals()
	_nm = nm
	_connect_nm_signals()
	_refresh_network_strip()
	if _nm != null and _nm.has_method("get_lobby_state"):
		_apply_lobby_state(_nm.get_lobby_state())


func open_modal() -> void:
	_sync_full_viewport_rect()
	_resolve_network_manager()
	_refresh_network_strip()
	visible = true
	if _modal_card != null:
		JapaneseUiTheme.reveal_modal_centered(_modal_card, 0.16)
	if _nm != null:
		if not _nm.is_multiplayer_active():
			_nm.start_discovery()
		_apply_lobby_state(_nm.get_lobby_state())
		_rebuild_discovered_rooms(_nm.get_discovered_rooms())


func close_modal() -> void:
	visible = false
	if _nm != null and not _nm.is_multiplayer_active():
		_nm.stop_discovery()
	closed.emit()


func _resolve_network_manager() -> void:
	if _nm == null:
		_nm = get_node_or_null("/root/NetworkManager")
	if _nm != null:
		_connect_nm_signals()


func _connect_nm_signals() -> void:
	if _nm == null or _nm_signals_connected:
		return
	_nm_signals_connected = true
	if _nm.has_signal("connection_state_changed"):
		_nm.connection_state_changed.connect(_on_nm_connection_state_changed)
	if _nm.has_signal("lobby_state_changed"):
		_nm.lobby_state_changed.connect(_on_nm_lobby_state_changed)
	if _nm.has_signal("chat_message_received"):
		_nm.chat_message_received.connect(_on_nm_chat_received)
	if _nm.has_signal("discovered_rooms_changed"):
		_nm.discovered_rooms_changed.connect(_on_nm_rooms_changed)
	if _nm.has_signal("upnp_status_changed"):
		_nm.upnp_status_changed.connect(_on_nm_upnp_changed)
	if _nm.has_signal("match_launch_requested"):
		_nm.match_launch_requested.connect(_on_nm_match_launch)
	if _nm.has_signal("telemetry_updated"):
		_nm.telemetry_updated.connect(_on_nm_telemetry_updated)


func _disconnect_nm_signals() -> void:
	if _nm == null or not _nm_signals_connected:
		return
	_nm_signals_connected = false
	for pair in [
		["connection_state_changed", _on_nm_connection_state_changed],
		["lobby_state_changed", _on_nm_lobby_state_changed],
		["chat_message_received", _on_nm_chat_received],
		["discovered_rooms_changed", _on_nm_rooms_changed],
		["upnp_status_changed", _on_nm_upnp_changed],
		["match_launch_requested", _on_nm_match_launch],
		["telemetry_updated", _on_nm_telemetry_updated],
	]:
		if _nm.has_signal(pair[0]) and _nm.is_connected(pair[0], pair[1]):
			_nm.disconnect(pair[0], pair[1])


# =============================================================================
# 1. UI CONSTRUCTION (SUMI-LACQUER & ANTIQUE GOLD MODAL)
# =============================================================================

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.028, 0.024, 0.045, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(960.0, 640.0)
	card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(26, 22, Color(1.0, 1.0, 1.0, 0.98)))
	center.add_child(card)
	_modal_card = card

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	card.add_child(root_v)

	# --- HEADER BAR ---
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	root_v.add_child(hdr_row)

	var close_btn := _make_btn("← Назад", Color(0.24, 0.16, 0.22), 116.0, 38.0)
	close_btn.pressed.connect(_on_close_pressed)
	hdr_row.add_child(close_btn)

	var title_h := HBoxContainer.new()
	title_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_h.alignment = BoxContainer.ALIGNMENT_CENTER
	title_h.add_theme_constant_override("separation", 10)
	hdr_row.add_child(title_h)

	var title := Label.new()
	title.text = "戦  ·  Сетевая игра"
	JapaneseUiTheme.style_display_label(title, 25, COL_TEXT_GOLD, true)
	title_h.add_child(title)

	hdr_row.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(38.0, 38.0), 5.0))

	root_v.add_child(JapaneseUiTheme.make_brush_divider(8.0, Color(1.0, 0.90, 0.56, 0.85)))

	# --- TOP NETWORK STATUS STRIP ---
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 6, 10))
	root_v.add_child(strip)

	var strip_v := VBoxContainer.new()
	strip_v.add_theme_constant_override("separation", 4)
	strip.add_child(strip_v)

	var strip_top := HBoxContainer.new()
	strip_top.add_theme_constant_override("separation", 10)
	strip_v.add_child(strip_top)

	_net_badge_lbl = Label.new()
	_net_badge_lbl.text = "● Radmin VPN"
	JapaneseUiTheme.style_ui_bold_label(_net_badge_lbl, 14, Color(0.32, 0.90, 0.56))
	strip_top.add_child(_net_badge_lbl)

	_net_ip_lbl = Label.new()
	_net_ip_lbl.text = "Ваш IP: 26.x.x.x:28960"
	_net_ip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_ui_bold_label(_net_ip_lbl, 15, COL_TEXT_WARM)
	strip_top.add_child(_net_ip_lbl)

	_upnp_lbl = Label.new()
	_upnp_lbl.text = ""
	_upnp_lbl.add_theme_font_size_override("font_size", 13)
	_upnp_lbl.add_theme_color_override("font_color", Color(0.68, 0.84, 1.0))
	strip_top.add_child(_upnp_lbl)

	_copy_ip_btn = _make_btn("Копировать IP", Color(0.20, 0.38, 0.56), 146.0, 34.0)
	_copy_ip_btn.pressed.connect(_on_copy_ip_pressed)
	strip_top.add_child(_copy_ip_btn)

	var tip_lbl := Label.new()
	tip_lbl.text = "Подключение через Radmin VPN, Tailscale или локальную сеть"
	tip_lbl.add_theme_font_size_override("font_size", 13)
	tip_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	strip_v.add_child(tip_lbl)

	# --- PRE-LOBBY CONTAINER (HOST / JOIN TABS) ---
	_pre_lobby_root = VBoxContainer.new()
	_pre_lobby_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pre_lobby_root.add_theme_constant_override("separation", 12)
	root_v.add_child(_pre_lobby_root)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	_pre_lobby_root.add_child(tab_row)

	_tab_host_btn = _make_btn("Создать комнату", Color(0.56, 0.18, 0.16), 240.0, 42.0)
	_tab_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_host_btn.pressed.connect(func() -> void: _select_pre_tab(0))
	tab_row.add_child(_tab_host_btn)

	_tab_join_btn = _make_btn("Найти и войти", Color(0.18, 0.36, 0.52), 240.0, 42.0)
	_tab_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_join_btn.pressed.connect(func() -> void: _select_pre_tab(1))
	tab_row.add_child(_tab_join_btn)

	_build_host_pane()
	_build_join_pane()

	# --- ACTIVE LOBBY ROOM CONTAINER ---
	_active_lobby_root = VBoxContainer.new()
	_active_lobby_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_active_lobby_root.add_theme_constant_override("separation", 10)
	_active_lobby_root.visible = false
	root_v.add_child(_active_lobby_root)
	_build_active_lobby_pane()

	# --- FOOTER STATUS LINE ---
	_status_lbl = Label.new()
	_status_lbl.text = "Создайте комнату или выберите бой из списка ниже."
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.80))
	root_v.add_child(_status_lbl)


func _build_host_pane() -> void:
	_host_pane = VBoxContainer.new()
	_host_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host_pane.add_theme_constant_override("separation", 12)
	_pre_lobby_root.add_child(_host_pane)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 8, 18))
	_host_pane.add_child(panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 14)
	panel.add_child(pv)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	pv.add_child(grid)

	grid.add_child(_mk_lbl("Название комнаты:"))
	_host_room_edit = LineEdit.new()
	_host_room_edit.text = "Долина Синсю · Бой"
	_host_room_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_host_room_edit)

	grid.add_child(_mk_lbl("Имя командира:"))
	_host_name_edit = LineEdit.new()
	_host_name_edit.text = "Сёгун"
	_host_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_host_name_edit)

	grid.add_child(_mk_lbl("Ваш клан:"))
	_host_civ_opt = _make_clan_option()
	_host_civ_opt.select(0)
	grid.add_child(_host_civ_opt)

	grid.add_child(_mk_lbl("Сетевой порт:"))
	_host_port_spin = SpinBox.new()
	_host_port_spin.min_value = 1024
	_host_port_spin.max_value = 65535
	_host_port_spin.value = DEFAULT_GAME_PORT
	_host_port_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_host_port_spin)

	_host_upnp_check = CheckBox.new()
	_host_upnp_check.text = "Автоматический проброс порта UPnP"
	_host_upnp_check.button_pressed = false
	pv.add_child(_host_upnp_check)

	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "После создания комнаты друзья увидят её автоматически во вкладке «Найти и войти» или смогут подключиться по вашему IP."
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", COL_TEXT_MUTED)
	pv.add_child(note)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(spacer)

	var create_btn := _make_btn("Создать комнату", Color(0.64, 0.18, 0.14), 260.0, 48.0)
	create_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	create_btn.add_theme_font_size_override("font_size", 18)
	JapaneseUiTheme.apply_hanko_button(create_btn, 22, 8, Color.WHITE, true)
	create_btn.pressed.connect(_on_create_lobby_pressed)
	pv.add_child(create_btn)


func _build_join_pane() -> void:
	_join_pane = VBoxContainer.new()
	_join_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_join_pane.add_theme_constant_override("separation", 10)
	_join_pane.visible = false
	_pre_lobby_root.add_child(_join_pane)

	# Player identity row
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 10)
	_join_pane.add_child(id_row)

	id_row.add_child(_mk_lbl("Ваше имя:"))
	_join_name_edit = LineEdit.new()
	_join_name_edit.text = "Даймё"
	_join_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_row.add_child(_join_name_edit)

	id_row.add_child(_mk_lbl("Клан:"))
	_join_civ_opt = _make_clan_option()
	_join_civ_opt.select(1)
	id_row.add_child(_join_civ_opt)

	# Auto-discovered LAN / Radmin VPN Rooms List
	var disc_panel := PanelContainer.new()
	disc_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	disc_panel.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 8, 12))
	_join_pane.add_child(disc_panel)

	var disc_v := VBoxContainer.new()
	disc_v.add_theme_constant_override("separation", 8)
	disc_panel.add_child(disc_v)

	var disc_hdr := HBoxContainer.new()
	disc_v.add_child(disc_hdr)

	var dlbl := Label.new()
	dlbl.text = "Найденные комнаты"
	dlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(dlbl, 16, COL_TEXT_GOLD, false)
	disc_hdr.add_child(dlbl)

	var refresh_btn := _make_btn("Обновить", Color(0.22, 0.34, 0.44), 104.0, 28.0)
	refresh_btn.pressed.connect(func() -> void:
		if _nm != null:
			_nm.start_discovery()
			_rebuild_discovered_rooms(_nm.get_discovered_rooms())
	)
	disc_hdr.add_child(refresh_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	disc_v.add_child(scroll)

	_rooms_list_box = VBoxContainer.new()
	_rooms_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_rooms_list_box)

	_rooms_empty_lbl = Label.new()
	_rooms_empty_lbl.text = "Поиск комнат в Radmin VPN и локальной сети... Создайте комнату у друга или подключитесь по прямому IP ниже."
	_rooms_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rooms_empty_lbl.add_theme_font_size_override("font_size", 13)
	_rooms_empty_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	_rooms_list_box.add_child(_rooms_empty_lbl)

	# Direct IP:Port row
	var direct_panel := PanelContainer.new()
	direct_panel.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 8, 12))
	_join_pane.add_child(direct_panel)

	var direct_row := HBoxContainer.new()
	direct_row.add_theme_constant_override("separation", 10)
	direct_panel.add_child(direct_row)

	direct_row.add_child(_mk_lbl("Прямой IP:Порт:"))
	_join_ip_edit = LineEdit.new()
	_join_ip_edit.placeholder_text = "26.x.x.x:28960"
	_join_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_ip_edit.text_submitted.connect(func(_t: String) -> void: _on_direct_join_pressed())
	direct_row.add_child(_join_ip_edit)

	var join_btn := _make_btn("Подключиться", Color(0.18, 0.50, 0.34), 168.0, 38.0)
	join_btn.pressed.connect(_on_direct_join_pressed)
	direct_row.add_child(join_btn)


func _build_active_lobby_pane() -> void:
	# Room Header Row
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 12)
	_active_lobby_root.add_child(rh)

	_room_title_lbl = Label.new()
	_room_title_lbl.text = "Комната: Долина Синсю"
	_room_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_title_lbl.add_theme_font_size_override("font_size", 18)
	_room_title_lbl.add_theme_color_override("font_color", COL_TEXT_GOLD)
	rh.add_child(_room_title_lbl)

	_room_role_lbl = Label.new()
	_room_role_lbl.text = "[ХОСТ]"
	_room_role_lbl.add_theme_font_size_override("font_size", 14)
	_room_role_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.36))
	rh.add_child(_room_role_lbl)

	_room_ping_lbl = Label.new()
	_room_ping_lbl.text = "Пинг: 0 ms · Отлично"
	_room_ping_lbl.add_theme_font_size_override("font_size", 13)
	_room_ping_lbl.add_theme_color_override("font_color", Color(0.32, 0.88, 0.54))
	rh.add_child(_room_ping_lbl)

	# Main split: Left = 5 Clan Slot Cards, Right = Live Lobby Chat
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	_active_lobby_root.add_child(split)

	var slots_v := VBoxContainer.new()
	slots_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_v.size_flags_stretch_ratio = 1.45
	slots_v.add_theme_constant_override("separation", 7)
	split.add_child(slots_v)

	_slot_cards.clear()
	for i in range(MAX_LOBBY_SLOTS):
		var slot_p := PanelContainer.new()
		slot_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SLOT, COL_GOLD_SOFT, 1, 6, 8))
		slots_v.add_child(slot_p)

		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 10)
		slot_p.add_child(sh)

		var bar := ColorRect.new()
		bar.color = TEAM_BAR_COLORS[i]
		bar.custom_minimum_size = Vector2(6.0, 38.0)
		sh.add_child(bar)

		var badge := Label.new()
		badge.custom_minimum_size = Vector2(76.0, 0.0)
		badge.text = "СЛОТ %d" % (i + 1)
		badge.add_theme_font_size_override("font_size", 12)
		badge.add_theme_color_override("font_color", COL_TEXT_GOLD)
		sh.add_child(badge)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = "Свободно"
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", COL_TEXT_WARM)
		sh.add_child(name_lbl)

		var civ_opt := _make_clan_option()
		civ_opt.custom_minimum_size = Vector2(180.0, 30.0)
		civ_opt.select(i)
		var slot_idx := i
		civ_opt.item_selected.connect(func(sel_idx: int) -> void: _on_slot_civ_changed(slot_idx, sel_idx))
		sh.add_child(civ_opt)

		var ping_lbl := Label.new()
		ping_lbl.custom_minimum_size = Vector2(58.0, 0.0)
		ping_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ping_lbl.text = ""
		ping_lbl.add_theme_font_size_override("font_size", 12)
		ping_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
		sh.add_child(ping_lbl)

		var ready_lbl := Label.new()
		ready_lbl.custom_minimum_size = Vector2(78.0, 0.0)
		ready_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ready_lbl.text = "○"
		ready_lbl.add_theme_font_size_override("font_size", 13)
		sh.add_child(ready_lbl)

		_slot_cards.append({
			"panel": slot_p,
			"badge": badge,
			"name": name_lbl,
			"civ_opt": civ_opt,
			"ping": ping_lbl,
			"ready": ready_lbl,
		})

	# Right pane: Live Lobby Chat
	var chat_p := PanelContainer.new()
	chat_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_p.size_flags_stretch_ratio = 1.0
	chat_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 6, 10))
	split.add_child(chat_p)

	var chat_v := VBoxContainer.new()
	chat_v.add_theme_constant_override("separation", 6)
	chat_p.add_child(chat_v)

	var ch_hdr := Label.new()
	ch_hdr.text = "ЧАТ КОМНАТЫ"
	ch_hdr.add_theme_font_size_override("font_size", 13)
	ch_hdr.add_theme_color_override("font_color", COL_TEXT_GOLD)
	chat_v.add_child(ch_hdr)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_font_size_override("normal_font_size", 13)
	chat_v.add_child(_chat_log)

	var chat_in_row := HBoxContainer.new()
	chat_in_row.add_theme_constant_override("separation", 6)
	chat_v.add_child(chat_in_row)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Сообщение союзникам / сопернику..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(func(_t: String) -> void: _on_send_chat_pressed())
	chat_in_row.add_child(_chat_input)

	var send_btn := _make_btn("Отправить", Color(0.24, 0.36, 0.50), 96.0, 32.0)
	send_btn.pressed.connect(_on_send_chat_pressed)
	chat_in_row.add_child(send_btn)

	# Host Controls Strip
	var ctrl_p := PanelContainer.new()
	ctrl_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 6, 10))
	_active_lobby_root.add_child(ctrl_p)

	_host_controls_box = HBoxContainer.new()
	_host_controls_box.add_theme_constant_override("separation", 12)
	ctrl_p.add_child(_host_controls_box)

	_host_controls_box.add_child(_mk_lbl("Кланы:"))
	_players_opt = OptionButton.new()
	for pc in [2, 3, 4, 5]:
		_players_opt.add_item(JapaneseUiTheme.format_clan_count(pc), pc)
	_players_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_ui and _nm != null:
			_nm.set_map_player_count(_players_opt.get_item_id(idx))
	)
	_host_controls_box.add_child(_players_opt)

	_host_controls_box.add_child(_mk_lbl("ИИ:"))
	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Лёгкая", 0)
	_diff_opt.add_item("Обычная", 1)
	_diff_opt.add_item("Сложная", 2)
	_diff_opt.select(1)
	_diff_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_ui and _nm != null:
			var diffs := ["easy", "normal", "hard"]
			_nm.set_difficulty(diffs[clampi(idx, 0, 2)])
	)
	_host_controls_box.add_child(_diff_opt)

	_reveal_check = CheckBox.new()
	_reveal_check.text = "Открыть карту"
	_reveal_check.toggled.connect(func(on: bool) -> void:
		if not _syncing_ui and _nm != null:
			_nm.set_reveal_map(on)
	)
	_host_controls_box.add_child(_reveal_check)

	_toggle_ai_btn = _make_btn("Убрать ИИ ботов", Color(0.46, 0.32, 0.14), 196.0, 34.0)
	_toggle_ai_btn.pressed.connect(func() -> void:
		if _nm != null:
			_nm.set_ai_bots_enabled(not bool(_nm.ai_bots_enabled))
	)
	_host_controls_box.add_child(_toggle_ai_btn)

	# Bottom Action Row
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 12)
	_active_lobby_root.add_child(act_row)

	var leave_btn := _make_btn("Покинуть комнату", Color(0.54, 0.18, 0.18), 180.0, 42.0)
	leave_btn.pressed.connect(_on_leave_room_pressed)
	act_row.add_child(leave_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_child(sp)

	_ready_btn = _make_btn("Готов к бою", Color(0.20, 0.48, 0.34), 180.0, 42.0)
	_ready_btn.pressed.connect(_on_toggle_ready_pressed)
	act_row.add_child(_ready_btn)

	_launch_btn = _make_btn("Начать бой", Color(0.72, 0.20, 0.14), 220.0, 44.0)
	_launch_btn.add_theme_font_size_override("font_size", 18)
	JapaneseUiTheme.apply_hanko_button(_launch_btn, 20, 7, Color.WHITE, true)
	_launch_btn.pressed.connect(_on_launch_pressed)
	act_row.add_child(_launch_btn)


# =============================================================================
# 2. STATE SYNC & EVENT HANDLERS
# =============================================================================

func _refresh_network_strip() -> void:
	var info := {
		"ip": "127.0.0.1",
		"badge": "Локальный ПК",
		"kind": "loopback",
	}
	if _nm != null and _nm.has_method("get_primary_address_info"):
		info = _nm.get_primary_address_info()
	_primary_ip_cached = str(info.get("ip", "127.0.0.1"))
	var badge := str(info.get("badge", "LAN"))
	var kind := str(info.get("kind", "lan"))

	if _net_badge_lbl != null:
		_net_badge_lbl.text = "● %s" % badge
		var col := Color(0.32, 0.90, 0.56) if (kind == "radmin" or kind == "tailscale") else Color(0.95, 0.78, 0.34)
		_net_badge_lbl.add_theme_color_override("font_color", col)
	if _net_ip_lbl != null:
		_net_ip_lbl.text = "Ваш IP для друзей: %s:%d" % [_primary_ip_cached, DEFAULT_GAME_PORT]
	if _join_ip_edit != null and _join_ip_edit.text.is_empty():
		_join_ip_edit.placeholder_text = "%s:%d" % [_primary_ip_cached, DEFAULT_GAME_PORT]


func _select_pre_tab(tab_idx: int) -> void:
	if _host_pane != null:
		_host_pane.visible = (tab_idx == 0)
	if _join_pane != null:
		_join_pane.visible = (tab_idx == 1)
	if _tab_host_btn != null:
		_style_btn(_tab_host_btn, Color(0.64, 0.20, 0.16) if tab_idx == 0 else Color(0.22, 0.18, 0.28))
	if _tab_join_btn != null:
		_style_btn(_tab_join_btn, Color(0.18, 0.44, 0.62) if tab_idx == 1 else Color(0.22, 0.18, 0.28))
	if tab_idx == 1 and _nm != null and not _nm.is_multiplayer_active():
		_nm.start_discovery()
		_rebuild_discovered_rooms(_nm.get_discovered_rooms())


func _apply_lobby_state(state: Dictionary) -> void:
	if _pre_lobby_root == null or _active_lobby_root == null:
		return
	var role := str(state.get("role", "offline"))
	var in_room := (role == "host" or role == "client")
	_pre_lobby_root.visible = not in_room
	_active_lobby_root.visible = in_room
	if not in_room:
		return

	_syncing_ui = true
	var is_host := (role == "host")
	var lteam := int(state.get("local_team", 0))
	var host_ip := str(state.get("host_ip", _primary_ip_cached))
	var port := int(state.get("port", DEFAULT_GAME_PORT))
	_room_title_lbl.text = "Комната: %s (%s:%d)" % [str(state.get("room_name", "")), host_ip, port]
	_room_role_lbl.text = "[ХОСТ]" if is_host else "[КЛИЕНТ · Клан %d]" % (lteam + 1)

	var pc := int(state.get("map_player_count", 2))
	for i in range(_players_opt.item_count):
		if _players_opt.get_item_id(i) == pc:
			_players_opt.select(i)
			break
	_players_opt.disabled = not is_host

	var diff := str(state.get("difficulty", "normal"))
	_diff_opt.select(0 if diff == "easy" else (2 if diff == "hard" else 1))
	_diff_opt.disabled = not is_host

	_reveal_check.set_pressed_no_signal(bool(state.get("reveal_map", false)))
	_reveal_check.disabled = not is_host

	var bots_on := bool(state.get("ai_bots_enabled", true))
	_toggle_ai_btn.visible = is_host
	_toggle_ai_btn.text = "Убрать ИИ ботов" if bots_on else "Только игроки"
	_style_btn(_toggle_ai_btn, Color(0.46, 0.32, 0.14) if bots_on else Color(0.20, 0.46, 0.34))

	var s_arr: Array = state.get("slots", [])
	var local_ready := false
	for i in range(mini(s_arr.size(), _slot_cards.size())):
		var s: Dictionary = s_arr[i]
		var ui: Dictionary = _slot_cards[i]
		var pid := int(s.get("peer_id", 0))
		var is_ai := bool(s.get("is_ai", false))
		var enabled := bool(s.get("enabled", false))
		var civ_key := str(s.get("civ", "oda"))
		var rdy := bool(s.get("ready", false))
		var pms := int(s.get("ping_ms", 0))

		var badge_lbl: Label = ui["badge"]
		var name_lbl: Label = ui["name"]
		var civ_opt: OptionButton = ui["civ_opt"]
		var ping_lbl: Label = ui["ping"]
		var ready_lbl: Label = ui["ready"]

		if pid > 0:
			badge_lbl.text = "ХОСТ" if pid == 1 else "ИГРОК"
			badge_lbl.add_theme_color_override("font_color", Color(0.36, 0.92, 0.60) if i == lteam else COL_TEXT_GOLD)
			name_lbl.text = str(s.get("name", "Игрок")) + (" (Вы)" if i == lteam else "")
			name_lbl.add_theme_color_override("font_color", COL_TEXT_WARM)
			ping_lbl.text = "ХОСТ" if pid == 1 else ("%d ms" % pms)
			ready_lbl.text = "✓ Готов" if rdy else "○ Ждёт"
			ready_lbl.add_theme_color_override("font_color", Color(0.34, 0.90, 0.54) if rdy else Color(0.92, 0.72, 0.30))
			if i == lteam:
				local_ready = rdy
		elif is_ai and enabled:
			badge_lbl.text = "ИИ БОТ"
			badge_lbl.add_theme_color_override("font_color", Color(0.66, 0.78, 0.96))
			name_lbl.text = str(s.get("name", "Сёгунат ИИ"))
			name_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
			ping_lbl.text = "ИИ"
			ready_lbl.text = "✓ Бот"
			ready_lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.90))
		else:
			badge_lbl.text = "ВЫКЛ"
			badge_lbl.add_theme_color_override("font_color", Color(0.46, 0.44, 0.52))
			name_lbl.text = "— Слот отключён (без ИИ) —"
			name_lbl.add_theme_color_override("font_color", Color(0.48, 0.46, 0.54))
			ping_lbl.text = ""
			ready_lbl.text = "—"
			ready_lbl.add_theme_color_override("font_color", Color(0.48, 0.46, 0.54))

		_select_clan_by_key(civ_opt, civ_key)
		civ_opt.visible = enabled or pid > 0
		civ_opt.disabled = not (i == lteam or (is_host and is_ai))

	_launch_btn.visible = is_host
	_launch_btn.disabled = not (_nm != null and _nm.can_launch_match())
	_ready_btn.visible = not is_host
	_ready_btn.text = "✓ Готов" if local_ready else "Готов к бою"
	_style_btn(_ready_btn, Color(0.20, 0.54, 0.34) if local_ready else Color(0.34, 0.42, 0.20))

	_syncing_ui = false


func _rebuild_discovered_rooms(rooms: Array) -> void:
	if _rooms_list_box == null:
		return
	for child in _rooms_list_box.get_children():
		if child != _rooms_empty_lbl:
			child.queue_free()

	_rooms_empty_lbl.visible = rooms.is_empty()
	for room in rooms:
		var r_ip := str(room.get("host_ip", "127.0.0.1"))
		var r_port := int(room.get("port", DEFAULT_GAME_PORT))
		var r_name := str(room.get("room_name", "Сэнгоку Бой"))
		var r_host := str(room.get("host_name", "Хост"))
		var r_pl := int(room.get("players", 1))
		var r_max := int(room.get("max_players", 2))
		var r_ingame := bool(room.get("in_game", false))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style(COL_BG_SLOT, COL_GOLD_SOFT, 1, 6, 8))
		_rooms_list_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_v)

		var rl := Label.new()
		rl.text = "%s  ·  Хост: %s" % [r_name, r_host]
		rl.add_theme_font_size_override("font_size", 14)
		rl.add_theme_color_override("font_color", COL_TEXT_GOLD)
		info_v.add_child(rl)

		var sub := Label.new()
		sub.text = "%s:%d  |  Игроки: %d/%d  |  %s" % [r_ip, r_port, r_pl, r_max, "В бою" if r_ingame else "Открыта"]
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", COL_TEXT_MUTED)
		info_v.add_child(sub)

		var enter_btn := _make_btn("Войти" if not r_ingame else "В бою", Color(0.20, 0.52, 0.34), 106.0, 34.0)
		enter_btn.disabled = r_ingame
		enter_btn.pressed.connect(func() -> void: _join_target(r_ip, r_port))
		row.add_child(enter_btn)


func _on_copy_ip_pressed() -> void:
	DisplayServer.clipboard_set(_primary_ip_cached)
	_copy_ip_btn.text = "✓ Скопировано!"
	_copy_reset_timer = 1.6


func _on_create_lobby_pressed() -> void:
	if _nm == null:
		return
	var rname := _host_room_edit.text.strip_edges()
	var hname := _host_name_edit.text.strip_edges()
	var port := int(_host_port_spin.value)
	var civ := _get_selected_clan_key(_host_civ_opt)
	var use_upnp := _host_upnp_check.button_pressed
	if _chat_log != null:
		_chat_log.clear()
	_nm.stop_discovery()
	_nm.host_room(rname, hname, port, civ, use_upnp)


func _on_direct_join_pressed() -> void:
	var target := _join_ip_edit.text.strip_edges()
	if target.is_empty():
		target = _primary_ip_cached
	_join_target(target, DEFAULT_GAME_PORT)


func _join_target(ip: String, port: int) -> void:
	if _nm == null:
		return
	var pname := _join_name_edit.text.strip_edges()
	var civ := _get_selected_clan_key(_join_civ_opt)
	if _chat_log != null:
		_chat_log.clear()
	_nm.stop_discovery()
	_nm.join_room(ip, port, pname, civ)


func _on_slot_civ_changed(slot_idx: int, item_idx: int) -> void:
	if _syncing_ui or _nm == null:
		return
	var key := str(CLAN_OPTIONS[clampi(item_idx, 0, CLAN_OPTIONS.size() - 1)]["key"])
	if slot_idx == _nm.get_local_team():
		_nm.set_local_civ(key)
	elif _nm.is_net_host():
		_nm.set_slot_civ(slot_idx, key)


func _on_toggle_ready_pressed() -> void:
	if _nm == null:
		return
	var lteam: int = int(_nm.get_local_team())
	var cur := false
	if lteam >= 0 and lteam < _nm.slots.size():
		cur = bool(_nm.slots[lteam].get("ready", false))
	_nm.set_local_ready(not cur)


func _on_launch_pressed() -> void:
	if _nm != null:
		_nm.launch_match()


func _on_leave_room_pressed() -> void:
	if _nm != null:
		_nm.leave_room()
		_nm.start_discovery()
		_rebuild_discovered_rooms(_nm.get_discovered_rooms())


func _on_close_pressed() -> void:
	close_modal()


func _on_send_chat_pressed() -> void:
	if _nm == null or _chat_input == null:
		return
	var msg := _chat_input.text.strip_edges()
	if msg.is_empty():
		return
	_chat_input.clear()
	_nm.send_chat(msg)


func _on_nm_connection_state_changed(_state: String, detail: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = detail


func _on_nm_lobby_state_changed(state: Dictionary) -> void:
	_apply_lobby_state(state)


func _on_nm_chat_received(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	if _chat_log == null:
		return
	var hex := "#e8c468"
	if sender_team >= 0 and sender_team < TEAM_BAR_COLORS.size():
		hex = "#" + TEAM_BAR_COLORS[sender_team].to_html(false)
	elif sender_team < 0:
		hex = "#9eb8d8"
	var safe_sender := sender_name.replace("[", "(").replace("]", ")")
	var safe_text := text.replace("[", "(").replace("]", ")")
	_chat_log.append_text("[color=#8b8fa3][%s][/color] [color=%s][b]%s:[/b][/color] %s\n" % [ts, hex, safe_sender, safe_text])


func _on_nm_rooms_changed(rooms: Array) -> void:
	_rebuild_discovered_rooms(rooms)


func _on_nm_upnp_changed(status: String, _ext_ip: String) -> void:
	if _upnp_lbl != null:
		_upnp_lbl.text = status


func _on_nm_match_launch(init_dict: Dictionary) -> void:
	visible = false
	match_started.emit(init_dict)


func _on_nm_telemetry_updated(stats: Dictionary) -> void:
	if _room_ping_lbl == null:
		return
	var ping := float(stats.get("rtt_ms", 0.0))
	var qual := str(stats.get("quality_label", "Отлично"))
	var qcol: Color = stats.get("quality_color", Color(0.32, 0.88, 0.54))
	_room_ping_lbl.text = "Пинг: %d ms · %s" % [int(round(ping)), qual]
	_room_ping_lbl.add_theme_color_override("font_color", qcol)


# =============================================================================
# 3. THEME HELPERS
# =============================================================================

func _make_clan_option() -> OptionButton:
	var opt := OptionButton.new()
	for i in range(CLAN_OPTIONS.size()):
		opt.add_item(str(CLAN_OPTIONS[i]["label"]), i)
	return opt


func _get_selected_clan_key(opt: OptionButton) -> String:
	var idx := clampi(opt.selected, 0, CLAN_OPTIONS.size() - 1)
	return str(CLAN_OPTIONS[idx]["key"])


func _select_clan_by_key(opt: OptionButton, key: String) -> void:
	for i in range(CLAN_OPTIONS.size()):
		if str(CLAN_OPTIONS[i]["key"]) == key:
			opt.select(i)
			return
	opt.select(0)


func _mk_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", COL_TEXT_WARM)
	return l


func _make_btn(txt: String, bg: Color, min_w: float, min_h: float) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color(0.99, 0.96, 0.88))
	_style_btn(b, bg)
	return b


func _style_btn(b: Button, bg: Color) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = COL_GOLD
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(6)
	b.add_theme_stylebox_override("normal", st)
	var hov := st.duplicate() as StyleBoxFlat
	hov.bg_color = bg.lightened(0.14)
	b.add_theme_stylebox_override("hover", hov)
	var prs := st.duplicate() as StyleBoxFlat
	prs.bg_color = bg.darkened(0.12)
	b.add_theme_stylebox_override("pressed", prs)
	var dis := st.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.18, 0.16, 0.22, 0.72)
	dis.border_color = Color(0.42, 0.36, 0.26, 0.55)
	b.add_theme_stylebox_override("disabled", dis)


func _panel_style(bg: Color, border: Color, bw: int = 2, radius: int = 8, margin: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(bw)
	st.set_corner_radius_all(radius)
	st.set_content_margin_all(margin)
	return st
