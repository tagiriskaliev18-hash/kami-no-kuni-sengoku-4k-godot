extends Control
class_name MultiplayerLobbyModal

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Render Cloud Rooms & Sengoku Clan Lobby
# Pure Cloud WebSocket Multiplayer (wss://okami-age-of-shoguns.onrender.com/ws):
#   - ZERO LAN, ZERO IP, ZERO Port, ZERO Radmin VPN / UPnP clutter!
#   - Header bar: Title "Онлайн-комнаты • Сервер Render" + live Render ping pill
#   - View A (Room Browser):
#       * Left: Create Room (Name, Starting Clan Cards + Washi Preview, Players 2-5,
#         Starting Age I-IV, Optional Samurai Code, "Создать комнату")
#       * Right: Join by Code + Live Scrollable Open Rooms List from Render
#   - View B (Inside Room Lobby — Host & Client):
#       * Gold Room Code Banner ("КОМНАТА: XXXXX") + 1-click "Скопировать код"
#       * 5-Slot Player/AI Roster with Clan Mon Crest PNG icons, Russian Clan
#         badges, Host/AI/Ready indicators & Host AI toggles
#       * Interactive 5-Clan Selector Bar (click to sync over Render, hover to preview)
#       * Always-visible Warm Washi Clan Dossier Panel (Crest, Name + Kanji,
#         Motto, Lore, Unique Unit Woodblock Portrait & Role, exact GameData.cs Bonuses)
#       * Live Room Chat + Host Match Settings + Footer ("Покинуть комнату" / "Начать битву")
# =============================================================================

signal closed()
signal match_started(init_dict: Dictionary)

const MAX_LOBBY_SLOTS := 6
const AGE_NAMES := ["I · Яёй", "II · Камакура", "III · Муромати", "IV · Сэнгоку"]
const AGE_ROMAN := ["I", "II", "III", "IV"]

# Authoritative 5 Sengoku Clans — synced 1:1 with scripts/sim/GameData.cs
const CLAN_OPTIONS := [
	{
		"key": "oda",
		"name": "Клан Ода",
		"name_en": "Clan Oda",
		"short": "Ода",
		"short_en": "Oda",
		"kanji": "織田",
		"label": "織田 · Клан Ода",
		"label_en": "織田 · Clan Oda",
		"color": Color(0.788, 0.192, 0.149, 1.0),
		"ink_color": Color(0.565, 0.110, 0.075, 1.0),
		"icon": "icons/civ_oda.png",
		"unit_icon": "icons/unit_oda_tanegashima.png",
		"tagline": "Пять лепестков · сталь, строй асигару и залпы тэппо",
		"tagline_en": "Five Petals · steel, ashigaru lines, and teppo volleys",
		"description": "Смелые новаторы провинции Овари. Полагаются на дешёвые фаланги асигару и залповых аркебузиров Ода с тактикой стрельбы в три шеренги.",
		"description_en": "Bold innovators of Owari province. Rely on low-cost ashigaru phalanxes and Oda three-rank tanegashima volley gunners.",
		"unique_name": "Залповый стрелок Ода",
		"unique_name_en": "Oda Three-Rank Tanegashima",
		"unique_role": "Двойной бронебойный залп тэппо с III эпохи",
		"unique_role_en": "Double armor-piercing teppo volley from Age III",
		"bonuses": [
			"Асигару дешевле на 20% и обучаются на 15% быстрее",
			"Пороховые отряды наносят +15% урона",
			"Кузницы и додзё быстрее на 15%; лучники юми +1 к дальности",
		],
		"bonuses_en": [
			"Ashigaru 20% cheaper and train 15% faster",
			"Gunpowder squads deal +15% damage",
			"Forges & Dojos work 15% faster; Yumi Archers +1 range & fire arrows",
		],
	},
	{
		"key": "takeda",
		"name": "Клан Такэда",
		"name_en": "Clan Takeda",
		"short": "Такэда",
		"short_en": "Takeda",
		"kanji": "武田",
		"label": "武田 · Клан Такэда",
		"label_en": "武田 · Clan Takeda",
		"color": Color(0.851, 0.467, 0.141, 1.0),
		"ink_color": Color(0.580, 0.275, 0.040, 1.0),
		"icon": "icons/civ_takeda.png",
		"unit_icon": "icons/unit_takeda_akazonae.png",
		"tagline": "Фуринкадзан · красная конница горного ветра",
		"tagline_en": "Furinkazan · crimson cavalry of the mountain wind",
		"description": "Повелители горной провинции Каи. Сметают вражеские армии сокрушительной огненной конницей Акадзонаэ и процветают на рисовых террасах.",
		"description_en": "Lords of Kai province. Sweep enemy armies with fiery Akazonae shock cavalry and prosper on rice terraces.",
		"unique_name": "Алый Всадник Акадзонаэ",
		"unique_name_en": "Takeda Akazonae Fire Cavalry",
		"unique_role": "Огненный разгон со взрывом и оглушением",
		"unique_role_en": "Fiery shock charge with blast and stun",
		"bonuses": [
			"Вся конница получает +20% к здоровью и +10% к скорости",
			"Рисовые поля дешевле на 25%; охота и ягоды +20% быстрее",
			"Клан накапливает Дух Ками на 15% быстрее",
		],
		"bonuses_en": [
			"All cavalry gains +20% HP and +10% move speed",
			"Rice farms cost 25% less wood; hunting & foraging 20% faster",
			"Generates Kami Spirit 15% faster",
		],
	},
	{
		"key": "tokugawa",
		"name": "Клан Токугава",
		"name_en": "Clan Tokugawa",
		"short": "Токугава",
		"short_en": "Tokugawa",
		"kanji": "徳川",
		"label": "徳川 · Клан Токугава",
		"label_en": "徳川 · Clan Tokugawa",
		"color": Color(0.141, 0.345, 0.659, 1.0),
		"ink_color": Color(0.105, 0.255, 0.495, 1.0),
		"icon": "icons/civ_tokugawa.png",
		"unit_icon": "icons/unit_tokugawa_hatamoto.png",
		"tagline": "Три листа мальвы · несокрушимые замки и стражи сёгуна",
		"tagline_en": "Three Hollyhock Leaves · unyielding castles & Shogunate guards",
		"description": "Терпеливые стратеги и хранители сёгуната. Их каменные цитадели исигаки неприступны, а золотые стражи Хатамото прикрывают союзников броневой аурой.",
		"description_en": "Patient strategists of the Shogunate. Unbreakable stone citadels and golden Hatamoto guards shielding allies with a defense aura.",
		"unique_name": "Страж Хатамото",
		"unique_name_en": "Tokugawa Hatamoto Guard",
		"unique_role": "Элитная тяжёлая броня и аура защиты союзников −20% урона",
		"unique_role_en": "Elite heavy armor & allied -20% damage protection aura",
		"bonuses": [
			"Прочность всех зданий растёт с эпохами: +10% / +20% / +30% / +40%",
			"Усадьбы дешевле на 30% по дереву; добыча камня +20%, дерева +10%",
			"Святилища и усадьбы дают +25% Духа Ками",
		],
		"bonuses_en": [
			"All building HP scales by Age: +10% / +20% / +30% / +40%",
			"Town Centers cost 30% less wood; stone +20%, wood +10%",
			"Shrines and Town Centers generate +25% Kami Spirit",
		],
	},
	{
		"key": "iga",
		"name": "Клан Ига",
		"name_en": "Clan Iga",
		"short": "Ига",
		"short_en": "Iga",
		"kanji": "伊賀",
		"label": "伊賀 · Клан Ига",
		"label_en": "伊賀 · Clan Iga",
		"color": Color(0.420, 0.220, 0.671, 1.0),
		"ink_color": Color(0.325, 0.145, 0.525, 1.0),
		"icon": "icons/civ_iga.png",
		"unit_icon": "icons/unit_iga_jonin.png",
		"tagline": "Тени туманных гор · ниндзюцу, яды и молниеносные засады",
		"tagline_en": "Shadows of Misty Peaks · ninjutsu, poison, and swift ambushes",
		"description": "Тайная конфедерация синоби из гор Ига. Их воины стремительно обходят фланги, осыпают врагов отравленными кунаями и богатеют с каждого трофея.",
		"description_en": "Secret shinobi confederation of Iga. Flank enemies swiftly, shower foes with poisoned kunai, and earn gold per kill.",
		"unique_name": "Дзёнин Ига",
		"unique_name_en": "Iga Jonin Shadow Master",
		"unique_role": "Тройной веер ядовитых кунаев с замедлением и ядом",
		"unique_role_en": "Triple fan of poisoned kunai with slow & poison DoT",
		"bonuses": [
			"Пехота и синоби быстрее на 12%; синоби дешевле на 15% по золоту",
			"Добыча золота быстрее на 15%; +8 Золота за каждого поверженного",
			"Дымовой рывок синоби и дзёнинов перезаряжается на 35% быстрее",
		],
		"bonuses_en": [
			"Infantry & Shinobi 12% faster; Shinobi cost 15% less gold",
			"Gold mining 15% faster; +8 Gold bounty per kill",
			"Smoke Dash cooldown 35% shorter",
		],
	},
	{
		"key": "uesugi",
		"name": "Клан Уэсуги",
		"name_en": "Clan Uesugi",
		"short": "Уэсуги",
		"short_en": "Uesugi",
		"kanji": "上杉",
		"label": "上杉 · Клан Уэсуги",
		"label_en": "上杉 · Clan Uesugi",
		"color": Color(0.122, 0.478, 0.451, 1.0),
		"ink_color": Color(0.085, 0.365, 0.345, 1.0),
		"icon": "icons/civ_uesugi.png",
		"unit_icon": "icons/unit_uesugi_yamabushi.png",
		"tagline": "Дракон Этиго · воины Бисямонтэна и мистики ямабуси",
		"tagline_en": "Dragon of Echigo · warriors of Bishamonten & Yamabushi mystics",
		"description": "Благородные защитники веры из снежного Этиго. Их самураи и монахи регенерируют в бою, а оммёдзи Ямабуси сокрушают врагов духовными взрывами и лечат войско.",
		"description_en": "Noble defenders of faith from Echigo. Samurai & monks regenerate while Yamabushi cast AoE spirit blasts and healing.",
		"unique_name": "Оммёдзи Ямабуси",
		"unique_name_en": "Uesugi Yamabushi Mystic",
		"unique_role": "Духовные взрывы по площади и мощное исцеление войска",
		"unique_role_en": "AoE spirit blasts and strong squad healing",
		"bonuses": [
			"Самураи, монахи и ямабуси: +15% здоровья и регенерация +1.5 HP/с",
			"Святилища и додзё дешевле на 20%; Небесная Кисть −15% к цене",
			"Поверженный враг восстанавливает +4 Духа Ками",
		],
		"bonuses_en": [
			"Samurai, Monks & Yamabushi: +15% HP & +1.5 HP/s regen",
			"Shrines & Dojos 20% cheaper; Celestial Brush powers 15% cheaper",
			"Killing an enemy restores +4 Kami Spirit",
		],
	},
]

const TEAM_BAR_COLORS := [
	Color(0.22, 0.52, 0.90),
	Color(0.86, 0.24, 0.22),
	Color(0.24, 0.72, 0.44),
	Color(0.88, 0.64, 0.18),
	Color(0.62, 0.34, 0.84),
	Color(0.14, 0.74, 0.78),
]

const COL_BG_SUBPANEL := Color(0.115, 0.092, 0.155, 0.95)
const COL_BG_SLOT := Color(0.135, 0.110, 0.180, 0.96)
const COL_GOLD := Color(0.90, 0.72, 0.32, 0.95)
const COL_GOLD_SOFT := Color(0.76, 0.60, 0.28, 0.70)
const COL_TEXT_WARM := Color(0.97, 0.93, 0.84)
const COL_TEXT_GOLD := Color(1.0, 0.88, 0.52)
const COL_TEXT_MUTED := Color(0.75, 0.74, 0.78)

var _nm: Node = null
var _nm_signals_connected: bool = false
var _icon_cache: Dictionary = {}

# Header cloud status widgets
var _modal_card: PanelContainer
var _cloud_pill: PanelContainer
var _cloud_status_lbl: Label
var _reconnect_btn: Button
var _status_lbl: Label

# Mode roots (View A = Room Browser, View B = Active Room Lobby)
var _browser_root: VBoxContainer
var _active_lobby_root: VBoxContainer

# View A: Create Room widgets
var _create_name_edit: LineEdit
var _create_players_opt: OptionButton
var _create_age_opt: OptionButton
var _create_code_edit: LineEdit
var _create_dip_check: CheckBox
var _create_btn: Button
var _create_selected_civ: String = "oda"
var _create_clan_btns: Dictionary = {}
var _create_clan_preview: Dictionary = {}

# View A: Open Rooms & Join by Code widgets
var _join_code_edit: LineEdit
var _join_code_btn: Button
var _refresh_rooms_btn: Button
var _rooms_list_box: VBoxContainer
var _rooms_empty_lbl: Label

# View B: Active Room widgets
var _room_code_lbl: Label
var _copy_code_btn: Button
var _room_role_lbl: Label
var _room_ping_lbl: Label
var _slot_cards: Array[Dictionary] = []
var _room_clan_btns: Dictionary = {}
var _room_clan_card: Dictionary = {}
var _room_local_civ: String = "oda"
var _room_inspected_civ: String = ""
var _room_inspected_context: String = ""
var _current_room_code: String = ""
var _all_ai_enabled_cached: bool = true

var _players_opt: OptionButton
var _age_opt: OptionButton
var _diff_opt: OptionButton
var _reveal_check: CheckBox
var _dip_check: CheckBox
var _team_preset_opt: OptionButton
var _toggle_ai_btn: Button
var _launch_btn: Button
var _client_wait_lbl: Label
var _chat_log: RichTextLabel
var _chat_input: LineEdit

# Runtime flags & timers
var _copy_reset_timer: float = 0.0
var _rooms_poll_accum: float = 0.0
var _cloud_connected: bool = false
var _cloud_ping_ms: int = 0
var _syncing_ui: bool = false

# Automated QA helper state (--open-mp-room)
var _qa_pending_create: bool = false
var _qa_pending_clan: String = "takeda"
var _qa_want_welcome_chat: bool = false
var _qa_sent_chat: bool = false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = JapaneseUiTheme.create_master_theme()
	visible = false

	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		var pref := str(gs.get("player_civ"))
		if _has_clan_key(pref):
			_create_selected_civ = pref
			_room_local_civ = pref
		if gs.has_signal("language_changed") and not gs.is_connected("language_changed", _on_gs_language_changed):
			gs.connect("language_changed", _on_gs_language_changed)

	_build_ui()
	_resolve_network_manager()
	_refresh_create_clan_selector()
	_refresh_room_clan_selector()
	_update_clan_details_card(_room_clan_card, _room_local_civ, Loc.t("Ваш клан", "Your Clan"))
	Loc.apply_to_tree(self)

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
			if _modal_card != null:
				var target_w := clampf(sz.x - 44.0, 980.0, 1260.0)
				var target_h := clampf(sz.y - 34.0, 656.0, 810.0)
				_modal_card.custom_minimum_size = Vector2(target_w, target_h)
			return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if _copy_reset_timer > 0.0:
		_copy_reset_timer -= delta
		if _copy_reset_timer <= 0.0 and _copy_code_btn != null:
			_copy_code_btn.text = "Скопировать код"

	# Auto-refresh open rooms list every 5s while browsing connected on Render
	if visible and _browser_root != null and _browser_root.visible and _cloud_connected and _nm != null:
		_rooms_poll_accum += delta
		if _rooms_poll_accum >= 5.0:
			_rooms_poll_accum = 0.0
			if _nm.has_method("request_rooms_list"):
				_nm.request_rooms_list()


func set_network_manager(nm: Node) -> void:
	if _nm == nm:
		return
	_disconnect_nm_signals()
	_nm = nm
	_connect_nm_signals()
	_sync_initial_cloud_state()


func _on_gs_language_changed(_lang: String) -> void:
	Loc.apply_to_tree(self)
	_refresh_create_clan_selector()
	_refresh_room_clan_selector()
	_refresh_room_clan_card_default()
	if _nm != null and _nm.has_method("get_lobby_state"):
		_apply_lobby_state(_nm.get_lobby_state())
		if _nm.get("open_rooms") is Array:
			_rebuild_open_rooms(_nm.get("open_rooms") as Array)


func open_modal() -> void:
	_sync_full_viewport_rect()
	_resolve_network_manager()
	visible = true
	_rooms_poll_accum = 0.0
	if _modal_card != null:
		JapaneseUiTheme.reveal_modal_centered(_modal_card, 0.16)
	if _nm != null:
		_sync_initial_cloud_state()
		if not _cloud_connected and _nm.has_method("connect_cloud"):
			_set_cloud_badge(false, "Подключение к Render...")
			_nm.connect_cloud()
		elif _cloud_connected and _nm.has_method("request_rooms_list"):
			_nm.request_rooms_list()


func open_qa_cloud_room(clan_key: String = "takeda") -> void:
	_qa_pending_clan = str(_get_clan_def(clan_key).get("key", "takeda"))
	_qa_pending_create = true
	_qa_want_welcome_chat = true
	_qa_sent_chat = false
	_create_selected_civ = _qa_pending_clan
	_room_local_civ = _qa_pending_clan
	_refresh_create_clan_selector()
	open_modal()
	if _cloud_connected:
		_trigger_qa_cloud_room_create()


func close_modal() -> void:
	_qa_pending_create = false
	visible = false
	closed.emit()


func _resolve_network_manager() -> void:
	if _nm == null:
		_nm = get_node_or_null("/root/NetworkManager")
	if _nm != null:
		_connect_nm_signals()


func _sync_initial_cloud_state() -> void:
	if _nm == null:
		return
	if _nm.has_method("get_lobby_state"):
		var st: Dictionary = _nm.get_lobby_state()
		var connected := bool(st.get("connected_to_cloud", false))
		_cloud_ping_ms = int(st.get("cloud_ping_ms", 0))
		if connected:
			_set_cloud_badge(true, "")
		else:
			_set_cloud_badge(false, "Подключение к Render...")
		_apply_lobby_state(st)


func _connect_nm_signals() -> void:
	if _nm == null or _nm_signals_connected:
		return
	_nm_signals_connected = true
	if _nm.has_signal("cloud_connection_changed"):
		_nm.cloud_connection_changed.connect(_on_nm_cloud_connection_changed)
	if _nm.has_signal("rooms_list_updated"):
		_nm.rooms_list_updated.connect(_on_nm_rooms_list_updated)
	if _nm.has_signal("lobby_state_changed"):
		_nm.lobby_state_changed.connect(_on_nm_lobby_state_changed)
	if _nm.has_signal("chat_message_received"):
		_nm.chat_message_received.connect(_on_nm_chat_received)
	if _nm.has_signal("network_error"):
		_nm.network_error.connect(_on_nm_network_error)
	if _nm.has_signal("room_closed"):
		_nm.room_closed.connect(_on_nm_room_closed)
	if _nm.has_signal("match_launch_requested"):
		_nm.match_launch_requested.connect(_on_nm_match_launch)
	if _nm.has_signal("telemetry_updated"):
		_nm.telemetry_updated.connect(_on_nm_telemetry_updated)


func _disconnect_nm_signals() -> void:
	if _nm == null or not _nm_signals_connected:
		return
	_nm_signals_connected = false
	for pair in [
		["cloud_connection_changed", _on_nm_cloud_connection_changed],
		["rooms_list_updated", _on_nm_rooms_list_updated],
		["lobby_state_changed", _on_nm_lobby_state_changed],
		["chat_message_received", _on_nm_chat_received],
		["network_error", _on_nm_network_error],
		["room_closed", _on_nm_room_closed],
		["match_launch_requested", _on_nm_match_launch],
		["telemetry_updated", _on_nm_telemetry_updated],
	]:
		if _nm.has_signal(pair[0]) and _nm.is_connected(pair[0], pair[1]):
			_nm.disconnect(pair[0], pair[1])


# =============================================================================
# 1. UI CONSTRUCTION (PURE RENDER CLOUD ROOMS + WASHI CLAN DOSSIER)
# =============================================================================

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.024, 0.020, 0.040, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1200.0, 760.0)
	card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(22, 16, Color(1.0, 1.0, 1.0, 0.98)))
	center.add_child(card)
	_modal_card = card

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	card.add_child(root_v)

	# --- HEADER BAR (Title + Live Render Cloud Pill + Hanko Seal) ---
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	root_v.add_child(hdr_row)

	var close_btn := _make_btn("← Назад", Color(0.24, 0.16, 0.22), 112.0, 34.0)
	close_btn.pressed.connect(_on_close_pressed)
	hdr_row.add_child(close_btn)

	var title := Label.new()
	title.text = "戦  ·  Онлайн-комнаты • Сервер Render"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_display_label(title, 22, COL_TEXT_GOLD, true)
	hdr_row.add_child(title)

	# Live Render Cloud Status Pill
	_cloud_pill = PanelContainer.new()
	_cloud_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cloud_pill.add_theme_stylebox_override("panel", _panel_style(Color(0.14, 0.12, 0.19, 0.95), COL_GOLD_SOFT, 1, 14, 6))
	hdr_row.add_child(_cloud_pill)

	var pill_row := HBoxContainer.new()
	pill_row.add_theme_constant_override("separation", 6)
	_cloud_pill.add_child(pill_row)

	_cloud_status_lbl = Label.new()
	_cloud_status_lbl.text = "○ Подключение к Render..."
	JapaneseUiTheme.style_ui_bold_label(_cloud_status_lbl, 12, Color(0.96, 0.78, 0.34))
	pill_row.add_child(_cloud_status_lbl)

	_reconnect_btn = _make_btn("↻", Color(0.26, 0.34, 0.46), 28.0, 24.0)
	_reconnect_btn.visible = false
	_reconnect_btn.tooltip_text = "Переподключиться к серверу Render"
	_reconnect_btn.pressed.connect(func() -> void:
		if _nm != null and _nm.has_method("connect_cloud"):
			_set_cloud_badge(false, "Подключение к Render...")
			_nm.connect_cloud()
	)
	pill_row.add_child(_reconnect_btn)

	hdr_row.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(34.0, 34.0), 5.0))

	root_v.add_child(JapaneseUiTheme.make_brush_divider(6.0, Color(1.0, 0.90, 0.56, 0.85)))

	# --- VIEW A: RENDER CLOUD ROOM BROWSER ---
	_browser_root = VBoxContainer.new()
	_browser_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_browser_root.add_theme_constant_override("separation", 10)
	root_v.add_child(_browser_root)
	_build_room_browser_pane()

	# --- VIEW B: INSIDE ROOM LOBBY (HOST & CLIENT) ---
	_active_lobby_root = VBoxContainer.new()
	_active_lobby_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_active_lobby_root.add_theme_constant_override("separation", 8)
	_active_lobby_root.visible = false
	root_v.add_child(_active_lobby_root)
	_build_active_lobby_pane()

	# --- FOOTER STATUS LINE ---
	_status_lbl = Label.new()
	_status_lbl.text = "Создайте онлайн-комнату или введите код комнаты друга."
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.80))
	root_v.add_child(_status_lbl)


# =============================================================================
# VIEW A — PURE RENDER CLOUD ROOM BROWSER (CREATE ROOM + OPEN ROOMS)
# =============================================================================

func _build_room_browser_pane() -> void:
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	_browser_root.add_child(split)

	# === LEFT COLUMN: CREATE ROOM ===
	var left_p := PanelContainer.new()
	left_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_p.size_flags_stretch_ratio = 1.12
	left_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 8, 14))
	split.add_child(left_p)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left_p.add_child(lv)

	var create_hdr := Label.new()
	create_hdr.text = "Создать комнату"
	JapaneseUiTheme.style_display_label(create_hdr, 19, COL_TEXT_GOLD, false)
	lv.add_child(create_hdr)

	var form_grid := GridContainer.new()
	form_grid.columns = 2
	form_grid.add_theme_constant_override("h_separation", 12)
	form_grid.add_theme_constant_override("v_separation", 8)
	lv.add_child(form_grid)

	form_grid.add_child(_mk_lbl("Имя командира:"))
	_create_name_edit = LineEdit.new()
	_create_name_edit.text = "Сёгун"
	_create_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_grid.add_child(_create_name_edit)

	form_grid.add_child(_mk_lbl("Число кланов:"))
	_create_players_opt = OptionButton.new()
	for pc in [2, 3, 4, 5, 6]:
		_create_players_opt.add_item(JapaneseUiTheme.format_clan_count(pc), pc)
	_create_players_opt.select(0)
	_create_players_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_grid.add_child(_create_players_opt)

	form_grid.add_child(_mk_lbl("Эпоха старта:"))
	_create_age_opt = OptionButton.new()
	for a_idx in range(AGE_NAMES.size()):
		_create_age_opt.add_item(AGE_NAMES[a_idx], a_idx + 1)
	_create_age_opt.select(0)
	_create_age_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_grid.add_child(_create_age_opt)

	form_grid.add_child(_mk_lbl("Код комнаты:"))
	_create_code_edit = LineEdit.new()
	_create_code_edit.placeholder_text = "Авто, напр. GD-ODA42"
	_create_code_edit.max_length = 14
	_create_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_grid.add_child(_create_code_edit)

	form_grid.add_child(_mk_lbl("Режим:"))
	_create_dip_check = CheckBox.new()
	_create_dip_check.text = "Дипломатия (союзы в бою)"
	_create_dip_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_grid.add_child(_create_dip_check)

	# Starting Clan Tactile Picker
	var clan_hdr_row := HBoxContainer.new()
	lv.add_child(clan_hdr_row)

	var clan_hdr := Label.new()
	clan_hdr.text = "Стартовый клан"
	clan_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_ui_bold_label(clan_hdr, 14, COL_TEXT_GOLD)
	clan_hdr_row.add_child(clan_hdr)

	var clan_hint := Label.new()
	clan_hint.text = "Клан можно сменить и внутри комнаты"
	clan_hint.add_theme_font_size_override("font_size", 11)
	clan_hint.add_theme_color_override("font_color", COL_TEXT_MUTED)
	clan_hdr_row.add_child(clan_hint)

	var create_clan_row := HBoxContainer.new()
	create_clan_row.add_theme_constant_override("separation", 6)
	lv.add_child(create_clan_row)

	_create_clan_btns.clear()
	for cd in CLAN_OPTIONS:
		var ckey: String = str(cd["key"])
		var cbtn := _make_clan_crest_button(cd, 36.0)
		cbtn.pressed.connect(func() -> void:
			_play_click()
			_create_selected_civ = ckey
			_refresh_create_clan_selector()
		)
		cbtn.mouse_entered.connect(func() -> void:
			_refresh_compact_clan_banner(_create_clan_preview, ckey)
		)
		cbtn.mouse_exited.connect(func() -> void:
			_refresh_compact_clan_banner(_create_clan_preview, _create_selected_civ)
		)
		create_clan_row.add_child(cbtn)
		_create_clan_btns[ckey] = cbtn

	# Compact Warm Washi Clan Preview Strip
	_create_clan_preview = _build_compact_clan_banner()
	lv.add_child(_create_clan_preview["root"])

	var sp_l := Control.new()
	sp_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(sp_l)

	_create_btn = _make_btn("Создать комнату", Color(0.68, 0.18, 0.14), 248.0, 44.0)
	_create_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_create_btn.add_theme_font_size_override("font_size", 17)
	JapaneseUiTheme.apply_hanko_button(_create_btn, 24, 8, Color.WHITE, true)
	_create_btn.pressed.connect(_on_create_room_pressed)
	lv.add_child(_create_btn)

	# === RIGHT COLUMN: OPEN ROOMS & JOIN BY CODE ===
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.size_flags_stretch_ratio = 1.0
	right_v.add_theme_constant_override("separation", 10)
	split.add_child(right_v)

	# Join by Code Box
	var code_p := PanelContainer.new()
	code_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 8, 12))
	right_v.add_child(code_p)

	var code_v := VBoxContainer.new()
	code_v.add_theme_constant_override("separation", 8)
	code_p.add_child(code_v)

	var code_hdr := Label.new()
	code_hdr.text = "Войти по коду комнаты"
	JapaneseUiTheme.style_display_label(code_hdr, 17, COL_TEXT_GOLD, false)
	code_v.add_child(code_hdr)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	code_v.add_child(code_row)

	_join_code_edit = LineEdit.new()
	_join_code_edit.placeholder_text = "Код комнаты, напр. GD-ODA42"
	_join_code_edit.max_length = 14
	_join_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_by_code_pressed())
	code_row.add_child(_join_code_edit)

	_join_code_btn = _make_btn("Войти по коду", Color(0.18, 0.50, 0.34), 154.0, 36.0)
	_join_code_btn.pressed.connect(_on_join_by_code_pressed)
	code_row.add_child(_join_code_btn)

	# Open Rooms List Box
	var list_p := PanelContainer.new()
	list_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 8, 12))
	right_v.add_child(list_p)

	var list_v := VBoxContainer.new()
	list_v.add_theme_constant_override("separation", 8)
	list_p.add_child(list_v)

	var list_hdr := HBoxContainer.new()
	list_hdr.add_theme_constant_override("separation", 8)
	list_v.add_child(list_hdr)

	var open_lbl := Label.new()
	open_lbl.text = "Открытые комнаты"
	open_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(open_lbl, 17, COL_TEXT_GOLD, false)
	list_hdr.add_child(open_lbl)

	_refresh_rooms_btn = _make_btn("Обновить список", Color(0.22, 0.34, 0.46), 148.0, 30.0)
	_refresh_rooms_btn.add_theme_font_size_override("font_size", 13)
	_refresh_rooms_btn.pressed.connect(_on_refresh_rooms_pressed)
	list_hdr.add_child(_refresh_rooms_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_v.add_child(scroll)

	_rooms_list_box = VBoxContainer.new()
	_rooms_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_rooms_list_box)

	_rooms_empty_lbl = Label.new()
	_rooms_empty_lbl.text = "Пока нет открытых комнат на сервере Render. Создайте свою комнату слева или введите код комнаты друга выше."
	_rooms_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rooms_empty_lbl.add_theme_font_size_override("font_size", 13)
	_rooms_empty_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	_rooms_list_box.add_child(_rooms_empty_lbl)


# =============================================================================
# VIEW B — INSIDE ROOM LOBBY (ROOM CODE BANNER + ROSTER + CLAN DOSSIER)
# =============================================================================

func _build_active_lobby_pane() -> void:
	# --- TOP ROOM CODE BANNER ---
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", _panel_style(Color(0.155, 0.118, 0.195, 0.96), COL_GOLD, 1, 7, 8))
	_active_lobby_root.add_child(banner)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	banner.add_child(bh)

	var code_badge := PanelContainer.new()
	code_badge.add_theme_stylebox_override("panel", _panel_style(Color(0.26, 0.16, 0.08, 0.96), COL_GOLD, 2, 6, 6))
	bh.add_child(code_badge)

	_room_code_lbl = Label.new()
	_room_code_lbl.text = "КОМНАТА: ——"
	JapaneseUiTheme.style_display_label(_room_code_lbl, 19, COL_TEXT_GOLD, true)
	code_badge.add_child(_room_code_lbl)

	_copy_code_btn = _make_btn("Скопировать код", Color(0.20, 0.40, 0.56), 156.0, 32.0)
	_copy_code_btn.pressed.connect(_on_copy_code_pressed)
	bh.add_child(_copy_code_btn)

	var bh_sp := Control.new()
	bh_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(bh_sp)

	_room_role_lbl = Label.new()
	_room_role_lbl.text = "ХОСТ"
	JapaneseUiTheme.style_ui_bold_label(_room_role_lbl, 13, Color(0.95, 0.78, 0.36))
	bh.add_child(_room_role_lbl)

	_room_ping_lbl = Label.new()
	_room_ping_lbl.text = "Пинг Render: —"
	JapaneseUiTheme.style_ui_bold_label(_room_ping_lbl, 13, Color(0.32, 0.88, 0.54))
	bh.add_child(_room_ping_lbl)

	# --- MAIN 2-COLUMN SPLIT ---
	# Left  (56%): 5 Player/AI Roster Rows with Clan Mon Badges + Interactive 5-Clan Selector Bar
	# Right (44%): Always-Visible Warm Washi Clan Dossier Panel + Compact Room Chat
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	_active_lobby_root.add_child(split)

	# === LEFT COLUMN ===
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.24
	left_col.add_theme_constant_override("separation", 8)
	split.add_child(left_col)

	var slots_v := VBoxContainer.new()
	slots_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_v.add_theme_constant_override("separation", 5)
	left_col.add_child(slots_v)

	_slot_cards.clear()
	for i in range(MAX_LOBBY_SLOTS):
		var slot_p := PanelContainer.new()
		slot_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SLOT, COL_GOLD_SOFT, 1, 6, 5))
		slots_v.add_child(slot_p)

		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 7)
		slot_p.add_child(sh)

		var bar := ColorRect.new()
		bar.color = TEAM_BAR_COLORS[i]
		bar.custom_minimum_size = Vector2(5.0, 34.0)
		sh.add_child(bar)

		# Clickable Clan Mon Crest PNG badge on every active player slot
		var clan_btn := Button.new()
		clan_btn.custom_minimum_size = Vector2(36.0, 36.0)
		clan_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clan_btn.focus_mode = Control.FOCUS_NONE
		clan_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clan_btn.tooltip_text = "Показать описание клана"
		var slot_idx := i
		clan_btn.pressed.connect(func() -> void: _on_slot_inspect_pressed(slot_idx))
		clan_btn.mouse_entered.connect(func() -> void: _on_slot_hover_entered(slot_idx))
		clan_btn.mouse_exited.connect(_on_room_clan_hover_exited)
		sh.add_child(clan_btn)

		var kamon_tr := TextureRect.new()
		kamon_tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		kamon_tr.offset_left = 3.0
		kamon_tr.offset_top = 3.0
		kamon_tr.offset_right = -3.0
		kamon_tr.offset_bottom = -3.0
		kamon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		kamon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		kamon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clan_btn.add_child(kamon_tr)

		var badge := Label.new()
		badge.custom_minimum_size = Vector2(54.0, 0.0)
		badge.text = "СЛОТ %d" % (i + 1)
		JapaneseUiTheme.style_ui_bold_label(badge, 11, COL_TEXT_GOLD)
		sh.add_child(badge)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = "Свободно"
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		JapaneseUiTheme.style_ui_bold_label(name_lbl, 13, COL_TEXT_WARM)
		sh.add_child(name_lbl)

		var civ_opt := _make_clan_option()
		civ_opt.custom_minimum_size = Vector2(150.0, 30.0)
		civ_opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		civ_opt.add_theme_font_size_override("font_size", 12)
		civ_opt.select(i % CLAN_OPTIONS.size())
		civ_opt.item_selected.connect(func(sel_idx: int) -> void: _on_slot_civ_changed(slot_idx, sel_idx))
		civ_opt.get_popup().id_focused.connect(func(id: int) -> void:
			if id >= 0 and id < CLAN_OPTIONS.size():
				_update_clan_details_card(_room_clan_card, str(CLAN_OPTIONS[id]["key"]), "Предпросмотр")
		)
		civ_opt.get_popup().popup_hide.connect(_on_room_clan_hover_exited)
		sh.add_child(civ_opt)

		var team_opt := OptionButton.new()
		team_opt.custom_minimum_size = Vector2(62.0, 28.0)
		team_opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		team_opt.add_theme_font_size_override("font_size", 11)
		team_opt.tooltip_text = "Команда (1..6)"
		for ti in range(MAX_LOBBY_SLOTS):
			team_opt.add_item("К%d" % (ti + 1), ti)
		team_opt.select(i)
		team_opt.item_selected.connect(func(sel_team: int) -> void:
			if not _syncing_ui and _nm != null and _nm.has_method("set_slot_alliance"):
				_nm.call("set_slot_alliance", slot_idx, sel_team)
		)
		sh.add_child(team_opt)

		# Host per-slot AI toggle button (shown on non-human active slots for Host)
		var ai_toggle := _make_btn("ИИ", Color(0.24, 0.34, 0.48), 54.0, 28.0)
		ai_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ai_toggle.add_theme_font_size_override("font_size", 11)
		ai_toggle.visible = false
		ai_toggle.pressed.connect(func() -> void: _on_slot_ai_toggle_pressed(slot_idx))
		sh.add_child(ai_toggle)

		var status_lbl := Label.new()
		status_lbl.custom_minimum_size = Vector2(68.0, 0.0)
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status_lbl.text = "○"
		JapaneseUiTheme.style_ui_bold_label(status_lbl, 12, COL_TEXT_MUTED)
		sh.add_child(status_lbl)

		_slot_cards.append({
			"panel": slot_p,
			"bar": bar,
			"clan_btn": clan_btn,
			"kamon": kamon_tr,
			"badge": badge,
			"name": name_lbl,
			"civ_opt": civ_opt,
			"team_opt": team_opt,
			"ai_toggle": ai_toggle,
			"status": status_lbl,
			"civ_key": str(CLAN_OPTIONS[i % CLAN_OPTIONS.size()]["key"]),
			"active": false,
			"ai_enabled": false,
		})

	# Interactive 5-Clan Selector Bar (Host AND Client!)
	var pick_p := PanelContainer.new()
	pick_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 7, 8))
	left_col.add_child(pick_p)

	var pick_v := VBoxContainer.new()
	pick_v.add_theme_constant_override("separation", 6)
	pick_p.add_child(pick_v)

	var pick_hdr_row := HBoxContainer.new()
	pick_v.add_child(pick_hdr_row)

	var pick_hdr := Label.new()
	pick_hdr.text = "Выбор вашего клана"
	pick_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(pick_hdr, 14, COL_TEXT_GOLD, false)
	pick_hdr_row.add_child(pick_hdr)

	var pick_hint := Label.new()
	pick_hint.text = "Наведите для обзора · клик для выбора"
	pick_hint.add_theme_font_size_override("font_size", 11)
	pick_hint.add_theme_color_override("font_color", COL_TEXT_MUTED)
	pick_hdr_row.add_child(pick_hint)

	var clan_bar := HBoxContainer.new()
	clan_bar.add_theme_constant_override("separation", 6)
	pick_v.add_child(clan_bar)

	_room_clan_btns.clear()
	for cd in CLAN_OPTIONS:
		var ckey: String = str(cd["key"])
		var cbtn := _make_clan_crest_button(cd, 36.0)
		cbtn.pressed.connect(func() -> void: _on_room_clan_card_pressed(ckey))
		cbtn.mouse_entered.connect(func() -> void:
			var tag := "Ваш клан" if ckey == _room_local_civ else "Предпросмотр"
			_update_clan_details_card(_room_clan_card, ckey, tag)
		)
		cbtn.mouse_exited.connect(_on_room_clan_hover_exited)
		clan_bar.add_child(cbtn)
		_room_clan_btns[ckey] = cbtn

	# === RIGHT COLUMN: WARM WASHI CLAN DOSSIER + COMPACT ROOM CHAT ===
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.add_theme_constant_override("separation", 8)
	split.add_child(right_col)

	_room_clan_card = _build_washi_clan_details_card(true)
	var room_card_root: Control = _room_clan_card["root"]
	room_card_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_card_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room_card_root.size_flags_stretch_ratio = 1.50
	right_col.add_child(room_card_root)

	# Compact Room Chat
	var chat_p := PanelContainer.new()
	chat_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_p.size_flags_stretch_ratio = 0.84
	chat_p.custom_minimum_size = Vector2(0.0, 122.0)
	chat_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 7, 8))
	right_col.add_child(chat_p)

	var chat_v := VBoxContainer.new()
	chat_v.add_theme_constant_override("separation", 5)
	chat_p.add_child(chat_v)

	var ch_hdr := Label.new()
	ch_hdr.text = "ЧАТ КОМНАТЫ"
	JapaneseUiTheme.style_ui_bold_label(ch_hdr, 12, COL_TEXT_GOLD)
	chat_v.add_child(ch_hdr)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_font_size_override("normal_font_size", 12)
	chat_v.add_child(_chat_log)

	var chat_in_row := HBoxContainer.new()
	chat_in_row.add_theme_constant_override("separation", 6)
	chat_v.add_child(chat_in_row)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Сообщение игрокам в комнате..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.add_theme_font_size_override("font_size", 13)
	_chat_input.text_submitted.connect(func(_t: String) -> void: _on_send_chat_pressed())
	chat_in_row.add_child(_chat_input)

	var send_btn := _make_btn("Отправить", Color(0.24, 0.36, 0.50), 92.0, 28.0)
	send_btn.add_theme_font_size_override("font_size", 12)
	send_btn.pressed.connect(_on_send_chat_pressed)
	chat_in_row.add_child(send_btn)

	# --- HOST MATCH CONTROLS BAR ---
	var ctrl_p := PanelContainer.new()
	ctrl_p.add_theme_stylebox_override("panel", _panel_style(COL_BG_SUBPANEL, COL_GOLD_SOFT, 1, 6, 8))
	_active_lobby_root.add_child(ctrl_p)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 10)
	ctrl_p.add_child(ctrl_row)

	ctrl_row.add_child(_mk_lbl("Кланы:"))
	_players_opt = OptionButton.new()
	for pc in [2, 3, 4, 5, 6]:
		_players_opt.add_item(JapaneseUiTheme.format_clan_count(pc), pc)
	_players_opt.item_selected.connect(func(_idx: int) -> void: _push_room_config())
	ctrl_row.add_child(_players_opt)

	_team_preset_opt = OptionButton.new()
	_team_preset_opt.add_item("FFA", 0)
	_team_preset_opt.add_item("2v2", 1)
	_team_preset_opt.add_item("3v3", 2)
	_team_preset_opt.add_item("1v2", 3)
	_team_preset_opt.add_item("2v3", 4)
	_team_preset_opt.add_item("2v2v2", 5)
	_team_preset_opt.item_selected.connect(func(idx: int) -> void: _on_lobby_team_preset_selected(idx))
	ctrl_row.add_child(_team_preset_opt)

	_dip_check = CheckBox.new()
	_dip_check.text = "Дипломатия"
	_dip_check.toggled.connect(func(on: bool) -> void:
		if not _syncing_ui and _nm != null and _nm.has_method("set_diplomacy_mode"):
			_nm.call("set_diplomacy_mode", on)
	)
	ctrl_row.add_child(_dip_check)

	ctrl_row.add_child(_mk_lbl("Эпоха:"))
	_age_opt = OptionButton.new()
	for a_idx in range(AGE_NAMES.size()):
		_age_opt.add_item(AGE_NAMES[a_idx], a_idx + 1)
	_age_opt.item_selected.connect(func(_idx: int) -> void: _push_room_config())
	ctrl_row.add_child(_age_opt)

	ctrl_row.add_child(_mk_lbl("ИИ:"))
	_diff_opt = OptionButton.new()
	_diff_opt.add_item("Лёгкая", 0)
	_diff_opt.add_item("Обычная", 1)
	_diff_opt.add_item("Сложная", 2)
	_diff_opt.select(1)
	_diff_opt.item_selected.connect(func(idx: int) -> void:
		if not _syncing_ui and _nm != null and _nm.has_method("set_difficulty"):
			_nm.set_difficulty(clampi(idx, 0, 2))
	)
	ctrl_row.add_child(_diff_opt)

	_reveal_check = CheckBox.new()
	_reveal_check.text = "Открыть карту"
	_reveal_check.toggled.connect(func(on: bool) -> void:
		if not _syncing_ui and _nm != null and _nm.has_method("set_reveal_map"):
			_nm.set_reveal_map(on)
	)
	ctrl_row.add_child(_reveal_check)

	var ctrl_sp := Control.new()
	ctrl_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_row.add_child(ctrl_sp)

	_toggle_ai_btn = _make_btn("Убрать ИИ ботов", Color(0.46, 0.32, 0.14), 176.0, 30.0)
	_toggle_ai_btn.pressed.connect(func() -> void:
		if _nm != null and _nm.has_method("set_all_ai_enabled"):
			_nm.set_all_ai_enabled(not _all_ai_enabled_cached)
	)
	ctrl_row.add_child(_toggle_ai_btn)

	# --- BOTTOM ACTION ROW ---
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 12)
	_active_lobby_root.add_child(act_row)

	var leave_btn := _make_btn("Покинуть комнату", Color(0.54, 0.18, 0.18), 178.0, 38.0)
	leave_btn.pressed.connect(_on_leave_room_pressed)
	act_row.add_child(leave_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_child(sp)

	_client_wait_lbl = Label.new()
	_client_wait_lbl.text = "Ожидание старта от хоста…"
	_client_wait_lbl.visible = false
	JapaneseUiTheme.style_ui_bold_label(_client_wait_lbl, 15, COL_TEXT_GOLD)
	act_row.add_child(_client_wait_lbl)

	_launch_btn = _make_btn("Начать битву", Color(0.72, 0.20, 0.14), 220.0, 40.0)
	_launch_btn.add_theme_font_size_override("font_size", 17)
	JapaneseUiTheme.apply_hanko_button(_launch_btn, 22, 6, Color.WHITE, true)
	_launch_btn.pressed.connect(_on_launch_pressed)
	act_row.add_child(_launch_btn)


# =============================================================================
# 2. WARM WASHI CLAN DOSSIER & TACTILE CLAN CREST BUILDERS
# =============================================================================

func _make_clan_crest_button(cd: Dictionary, icon_sz: float = 36.0) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Generous vertical room so Kanji never touches bottom border
	btn.custom_minimum_size = Vector2(90.0, icon_sz + 50.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 4.0
	vb.offset_top = 5.0
	vb.offset_right = -4.0
	vb.offset_bottom = -5.0
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var col: Color = cd["color"] as Color
	var tex := _load_icon(str(cd["icon"]))
	var frame_res := JapaneseUiTheme.make_woodblock_portrait(tex, icon_sz + 6.0, icon_sz, col, false, false)
	vb.add_child(frame_res["frame"])

	var name_l := Label.new()
	name_l.text = str(cd["short"])
	name_l.set_meta("_loc_en", str(cd.get("short_en", cd["short"])))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(name_l, 12, COL_TEXT_WARM)
	vb.add_child(name_l)

	var kanji_l := Label.new()
	kanji_l.text = str(cd["kanji"])
	kanji_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kanji_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kanji_l.add_theme_font_size_override("font_size", 10)
	kanji_l.add_theme_color_override("font_color", COL_TEXT_MUTED)
	vb.add_child(kanji_l)

	btn.set_meta("_name_lbl", name_l)
	btn.set_meta("_kanji_lbl", kanji_l)
	btn.set_meta("_clan_color", col)
	JapaneseUiTheme.attach_button_juice(btn, 1.03, 0.97)
	return btn


func _style_clan_crest_button(btn: Button, selected: bool) -> void:
	var col: Color = btn.get_meta("_clan_color", COL_GOLD) as Color
	var name_l: Label = btn.get_meta("_name_lbl", null) as Label
	var kanji_l: Label = btn.get_meta("_kanji_lbl", null) as Label

	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(7)
	st.set_content_margin_all(4)
	if selected:
		st.bg_color = Color(0.968, 0.930, 0.842, 0.99)
		st.border_color = col
		st.set_border_width_all(3)
		st.shadow_color = Color(col.r, col.g, col.b, 0.36)
		st.shadow_size = 5
	else:
		st.bg_color = Color(0.145, 0.120, 0.188, 0.92)
		st.border_color = Color(0.68, 0.56, 0.32, 0.55)
		st.set_border_width_all(1)

	var hov := st.duplicate() as StyleBoxFlat
	hov.border_color = col.lightened(0.18) if not selected else col
	hov.set_border_width_all(2 if not selected else 3)
	hov.bg_color = Color(0.992, 0.960, 0.885, 1.0) if selected else Color(0.205, 0.168, 0.255, 0.96)

	var prs := hov.duplicate() as StyleBoxFlat
	prs.bg_color = st.bg_color.darkened(0.08)

	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)

	if name_l != null:
		name_l.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_INK if selected else COL_TEXT_WARM)
	if kanji_l != null:
		kanji_l.add_theme_color_override("font_color", col.darkened(0.22) if selected else COL_TEXT_MUTED)


func _build_washi_clan_details_card(compact: bool) -> Dictionary:
	var outer := PanelContainer.new()
	outer.clip_contents = true
	outer.add_theme_stylebox_override("panel", _make_washi_card_style(JapaneseUiTheme.COL_VERMILION, 14 if compact else 18, 10 if compact else 14))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 7 if compact else 10)
	outer.add_child(root_v)

	# --- TOP HEADER: Mon Crest 56x56 + Name/Kanji + Motto + Context Pill ---
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_v.add_child(hdr)

	var kamon_sz := 56.0 if compact else 60.0
	var kamon_res := JapaneseUiTheme.make_woodblock_portrait(null, kamon_sz, kamon_sz - 6.0, COL_GOLD, false, false)
	hdr.add_child(kamon_res["frame"])

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.alignment = BoxContainer.ALIGNMENT_CENTER
	title_v.add_theme_constant_override("separation", 2)
	hdr.add_child(title_v)

	var title_top := HBoxContainer.new()
	title_top.add_theme_constant_override("separation", 8)
	title_v.add_child(title_top)

	var name_lbl := Label.new()
	name_lbl.text = "Клан Ода · 織田"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var df := JapaneseUiTheme.get_display_font()
	if df != null:
		name_lbl.add_theme_font_override("font", df)
	name_lbl.add_theme_font_size_override("font_size", 18 if compact else 21)
	name_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_CRIMSON_INK)
	title_top.add_child(name_lbl)

	var ctx_pill := PanelContainer.new()
	ctx_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ctx_pill.add_theme_stylebox_override("panel", _panel_style(Color(0.86, 0.78, 0.62, 0.92), Color(0.56, 0.42, 0.24, 0.75), 1, 5, 4))
	title_top.add_child(ctx_pill)

	var ctx_lbl := Label.new()
	ctx_lbl.text = "Ваш клан"
	JapaneseUiTheme.style_sumi_label(ctx_lbl, 11, JapaneseUiTheme.COL_SUMI_INK, true)
	ctx_pill.add_child(ctx_lbl)

	var tagline_lbl := Label.new()
	tagline_lbl.text = ""
	tagline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(tagline_lbl, 12 if compact else 13, JapaneseUiTheme.COL_SUMI_SUB, true)
	title_v.add_child(tagline_lbl)

	var accent_bar := ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(0.0, 2.0)
	accent_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accent_bar.color = JapaneseUiTheme.COL_VERMILION
	root_v.add_child(accent_bar)

	# --- FLAVOR DESCRIPTION ---
	var desc_lbl := Label.new()
	desc_lbl.text = ""
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(desc_lbl, 12 if compact else 13, JapaneseUiTheme.COL_SUMI_SUB, false)
	root_v.add_child(desc_lbl)

	# --- UNIQUE WARRIOR WOODBLOCK INSET ---
	var u_panel := PanelContainer.new()
	u_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.922, 0.868, 0.760, 0.95), Color(0.68, 0.54, 0.34, 0.78), 1, 7, 7 if compact else 9))
	root_v.add_child(u_panel)

	var u_row := HBoxContainer.new()
	u_row.add_theme_constant_override("separation", 10)
	u_panel.add_child(u_row)

	var unit_sz := 48.0 if compact else 56.0
	var unit_res := JapaneseUiTheme.make_woodblock_portrait(null, unit_sz, unit_sz - 6.0, COL_GOLD, false, false)
	u_row.add_child(unit_res["frame"])

	var u_text_v := VBoxContainer.new()
	u_text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	u_text_v.alignment = BoxContainer.ALIGNMENT_CENTER
	u_text_v.add_theme_constant_override("separation", 2)
	u_row.add_child(u_text_v)

	var u_tag := Label.new()
	u_tag.text = "Уникальный воин"
	JapaneseUiTheme.style_sumi_label(u_tag, 11, JapaneseUiTheme.COL_AMBER_INK, true)
	u_text_v.add_child(u_tag)

	var u_name := Label.new()
	u_name.text = ""
	JapaneseUiTheme.style_sumi_label(u_name, 14 if compact else 15, JapaneseUiTheme.COL_SUMI_INK, true)
	u_text_v.add_child(u_name)

	var u_role := Label.new()
	u_role.text = ""
	u_role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(u_role, 12 if compact else 13, JapaneseUiTheme.COL_SUMI_SUB, false)
	u_text_v.add_child(u_role)

	# --- PASSIVE BONUSES LIST (exact from GameData.cs) ---
	var bon_hdr := Label.new()
	bon_hdr.text = "Особенности клана"
	JapaneseUiTheme.style_sumi_label(bon_hdr, 12 if compact else 13, JapaneseUiTheme.COL_AMBER_INK, true)
	root_v.add_child(bon_hdr)

	var bon_v := VBoxContainer.new()
	bon_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bon_v.add_theme_constant_override("separation", 4 if compact else 6)
	root_v.add_child(bon_v)

	var bonus_labels: Array[Label] = []
	var bonus_dots: Array[Label] = []
	for _i in range(3):
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 6)
		bon_v.add_child(brow)

		var dot := Label.new()
		dot.text = "◆"
		dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		JapaneseUiTheme.style_sumi_label(dot, 11, JapaneseUiTheme.COL_CRIMSON_INK, true)
		brow.add_child(dot)
		bonus_dots.append(dot)

		var bl := Label.new()
		bl.text = ""
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		JapaneseUiTheme.style_sumi_label(bl, 12 if compact else 13, JapaneseUiTheme.COL_SUMI_INK, false)
		brow.add_child(bl)
		bonus_labels.append(bl)

	return {
		"root": outer,
		"compact": compact,
		"kamon_frame": kamon_res["frame"],
		"kamon_icon": kamon_res["icon"],
		"name_lbl": name_lbl,
		"ctx_pill": ctx_pill,
		"ctx_lbl": ctx_lbl,
		"tagline_lbl": tagline_lbl,
		"accent_bar": accent_bar,
		"desc_lbl": desc_lbl,
		"unit_frame": unit_res["frame"],
		"unit_icon": unit_res["icon"],
		"unit_name": u_name,
		"unit_role": u_role,
		"bonus_labels": bonus_labels,
		"bonus_dots": bonus_dots,
	}


func _update_clan_details_card(card: Dictionary, civ_key: String, context_tag: String) -> void:
	if card.is_empty():
		return
	var cd := _get_clan_def(civ_key)
	var col: Color = cd["color"] as Color
	var ink_col: Color = cd["ink_color"] as Color
	var compact := bool(card.get("compact", true))

	var root: PanelContainer = card["root"]
	root.add_theme_stylebox_override("panel", _make_washi_card_style(col, 14 if compact else 18, 10 if compact else 14))

	(card["kamon_icon"] as TextureRect).texture = _load_icon(str(cd["icon"]))
	_recolor_portrait_border(card["kamon_frame"] as PanelContainer, col)

	(card["unit_icon"] as TextureRect).texture = _load_icon(str(cd["unit_icon"]))
	_recolor_portrait_border(card["unit_frame"] as PanelContainer, col)

	var en := Loc.is_en()
	var name_lbl: Label = card["name_lbl"]
	name_lbl.set_meta("_loc_dynamic", true)
	name_lbl.text = "%s  ·  %s" % [str(cd["name_en"] if en else cd["name"]), str(cd["kanji"])]
	name_lbl.add_theme_color_override("font_color", ink_col)

	var ctx_lbl: Label = card["ctx_lbl"]
	var ctx_pill: PanelContainer = card["ctx_pill"]
	ctx_lbl.set_meta("_loc_dynamic", true)
	ctx_lbl.text = Loc.translate_text(context_tag) if en else context_tag
	var is_mine := (context_tag == "Ваш клан" or context_tag == "Выбранный клан" or context_tag == "Your Clan")
	ctx_pill.add_theme_stylebox_override(
		"panel",
		_panel_style(
			Color(col.r, col.g, col.b, 0.16) if is_mine else Color(0.84, 0.77, 0.62, 0.92),
			col if is_mine else Color(0.56, 0.44, 0.26, 0.72),
			1, 5, 4
		)
	)
	ctx_lbl.add_theme_color_override("font_color", ink_col if is_mine else JapaneseUiTheme.COL_SUMI_SUB)

	var tag_l := card["tagline_lbl"] as Label
	tag_l.set_meta("_loc_dynamic", true)
	tag_l.text = str(cd["tagline_en"] if en else cd["tagline"])
	(card["accent_bar"] as ColorRect).color = Color(col.r, col.g, col.b, 0.78)
	var desc_l := card["desc_lbl"] as Label
	desc_l.set_meta("_loc_dynamic", true)
	desc_l.text = str(cd["description_en"] if en else cd["description"])
	var un_l := card["unit_name"] as Label
	un_l.set_meta("_loc_dynamic", true)
	un_l.text = str(cd["unique_name_en"] if en else cd["unique_name"])
	var ur_l := card["unit_role"] as Label
	ur_l.set_meta("_loc_dynamic", true)
	ur_l.text = str(cd["unique_role_en"] if en else cd["unique_role"])

	var bonuses: Array = cd["bonuses_en"] if en else cd["bonuses"]
	var b_lbls: Array = card["bonus_labels"]
	var b_dots: Array = card["bonus_dots"]
	for i in range(b_lbls.size()):
		var bl: Label = b_lbls[i]
		bl.set_meta("_loc_dynamic", true)
		var bd: Label = b_dots[i]
		if i < bonuses.size():
			bl.text = str(bonuses[i])
			bl.visible = true
			bd.visible = true
			bd.add_theme_color_override("font_color", ink_col)
		else:
			bl.visible = false
			bd.visible = false


func _build_compact_clan_banner() -> Dictionary:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_washi_card_style(JapaneseUiTheme.COL_VERMILION, 12, 8))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)

	var unit_res := JapaneseUiTheme.make_woodblock_portrait(null, 50.0, 44.0, COL_GOLD, false, false)
	row.add_child(unit_res["frame"])

	var mid_v := VBoxContainer.new()
	mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_v.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_v.add_theme_constant_override("separation", 2)
	row.add_child(mid_v)

	var title_l := Label.new()
	JapaneseUiTheme.style_sumi_label(title_l, 14, JapaneseUiTheme.COL_CRIMSON_INK, true)
	mid_v.add_child(title_l)

	var unique_l := Label.new()
	unique_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(unique_l, 12, JapaneseUiTheme.COL_SUMI_INK, true)
	mid_v.add_child(unique_l)

	var bonus_l := Label.new()
	bonus_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(bonus_l, 12, JapaneseUiTheme.COL_SUMI_SUB, false)
	mid_v.add_child(bonus_l)

	return {
		"root": p,
		"unit_frame": unit_res["frame"],
		"unit_icon": unit_res["icon"],
		"title": title_l,
		"unique": unique_l,
		"bonus": bonus_l,
	}


func _refresh_compact_clan_banner(banner: Dictionary, civ_key: String) -> void:
	if banner.is_empty():
		return
	var cd := _get_clan_def(civ_key)
	var col: Color = cd["color"] as Color
	var ink: Color = cd["ink_color"] as Color
	(banner["root"] as PanelContainer).add_theme_stylebox_override("panel", _make_washi_card_style(col, 12, 8))
	(banner["unit_icon"] as TextureRect).texture = _load_icon(str(cd["unit_icon"]))
	_recolor_portrait_border(banner["unit_frame"] as PanelContainer, col)

	var en := Loc.is_en()
	var tl: Label = banner["title"]
	tl.set_meta("_loc_dynamic", true)
	tl.text = "%s · %s" % [str(cd["name_en"] if en else cd["name"]), str(cd["kanji"])]
	tl.add_theme_color_override("font_color", ink)

	var ul := banner["unique"] as Label
	ul.set_meta("_loc_dynamic", true)
	ul.text = "%s — %s" % [str(cd["unique_name_en"] if en else cd["unique_name"]), str(cd["unique_role_en"] if en else cd["unique_role"])]
	var bonuses: Array = cd["bonuses_en"] if en else cd["bonuses"]
	var bl := banner["bonus"] as Label
	bl.set_meta("_loc_dynamic", true)
	bl.text = "%s  ·  %s" % [str(bonuses[0]), str(bonuses[1])]


func _refresh_create_clan_selector() -> void:
	for ckey in _create_clan_btns.keys():
		var btn: Button = _create_clan_btns[ckey]
		_style_clan_crest_button(btn, str(ckey) == _create_selected_civ)
	_refresh_compact_clan_banner(_create_clan_preview, _create_selected_civ)


func _refresh_room_clan_selector() -> void:
	for ckey in _room_clan_btns.keys():
		var btn: Button = _room_clan_btns[ckey]
		_style_clan_crest_button(btn, str(ckey) == _room_local_civ)


func _refresh_room_clan_card_default() -> void:
	if not _room_inspected_civ.is_empty():
		_update_clan_details_card(_room_clan_card, _room_inspected_civ, _room_inspected_context)
	else:
		_update_clan_details_card(_room_clan_card, _room_local_civ, "Ваш клан")


# =============================================================================
# 3. RENDER CLOUD STATE SYNC & EVENT HANDLERS
# =============================================================================

func _set_cloud_badge(connected: bool, status_text: String = "") -> void:
	_cloud_connected = connected
	if _cloud_status_lbl == null:
		return
	if connected:
		var ping_part := (" (%d %s)" % [_cloud_ping_ms, Loc.t("мс", "ms")]) if _cloud_ping_ms > 0 else ""
		_cloud_status_lbl.set_meta("_loc_dynamic", true)
		_cloud_status_lbl.text = (Loc.t("● Подключено к Render%s", "● Connected to Render%s")) % ping_part
		_cloud_status_lbl.add_theme_color_override("font_color", Color(0.34, 0.92, 0.56))
		_cloud_pill.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.18, 0.13, 0.96), Color(0.32, 0.82, 0.50, 0.82), 1, 14, 6))
		if _reconnect_btn != null:
			_reconnect_btn.visible = false
	else:
		var msg := status_text if not status_text.is_empty() else "Подключение к Render..."
		var is_err := msg.contains("Ошибк") or msg.contains("Нет связи") or msg.contains("Отключ")
		_cloud_status_lbl.text = ("● %s" if is_err else "○ %s") % msg
		_cloud_status_lbl.add_theme_color_override("font_color", Color(0.96, 0.44, 0.40) if is_err else Color(0.96, 0.78, 0.34))
		_cloud_pill.add_theme_stylebox_override("panel", _panel_style(Color(0.18, 0.12, 0.16, 0.96), COL_GOLD_SOFT, 1, 14, 6))
		if _reconnect_btn != null:
			_reconnect_btn.visible = is_err


func _apply_lobby_state(state: Dictionary) -> void:
	if _browser_root == null or _active_lobby_root == null:
		return
	var role := str(state.get("role", "offline"))
	var rcode := str(state.get("room_code", ""))
	var in_room := (role == "host" or role == "client") and not rcode.is_empty()
	_browser_root.visible = not in_room
	_active_lobby_root.visible = in_room

	if state.has("cloud_ping_ms"):
		_cloud_ping_ms = int(state.get("cloud_ping_ms", _cloud_ping_ms))
	if state.has("connected_to_cloud"):
		var cc := bool(state.get("connected_to_cloud", _cloud_connected))
		if cc:
			_set_cloud_badge(true, "")

	if not in_room:
		_current_room_code = ""
		_room_inspected_civ = ""
		_room_inspected_context = ""
		return

	_syncing_ui = true
	_current_room_code = rcode
	var is_host := bool(state.get("is_host", role == "host"))
	var lteam := int(state.get("local_team", 0))

	_room_code_lbl.set_meta("_loc_dynamic", true)
	_room_role_lbl.set_meta("_loc_dynamic", true)
	_room_code_lbl.text = "%s: %s" % [Loc.t("КОМНАТА", "ROOM"), rcode]
	_room_role_lbl.text = Loc.t("ХОСТ", "HOST") if is_host else (Loc.t("ИГРОК · Слот %d", "PLAYER · Slot %d") % (lteam + 1))

	var p_show := int(state.get("e2e_ping_ms", 0))
	if p_show <= 0:
		p_show = int(state.get("cloud_ping_ms", _cloud_ping_ms))
	_update_room_ping_label(p_show)

	var pc := clampi(int(state.get("player_count", state.get("map_player_count", 2))), 2, MAX_LOBBY_SLOTS)
	for i in range(_players_opt.item_count):
		if _players_opt.get_item_id(i) == pc:
			_players_opt.select(i)
			break
	_players_opt.disabled = not is_host

	var is_dip := bool(state.get("diplomacy_mode", false))
	if _dip_check != null:
		_dip_check.set_pressed_no_signal(is_dip)
		_dip_check.disabled = not is_host
	if _team_preset_opt != null:
		_team_preset_opt.disabled = (not is_host) or is_dip
	var ta_raw: Variant = state.get("team_alliances", [0, 1, 2, 3, 4, 5])
	var ta_arr: Array = []
	if ta_raw is PackedInt32Array:
		for v in (ta_raw as PackedInt32Array):
			ta_arr.append(int(v))
	elif ta_raw is Array:
		ta_arr = ta_raw as Array

	var start_age := clampi(int(state.get("starting_age", 1)), 1, 4)
	for i in range(_age_opt.item_count):
		if _age_opt.get_item_id(i) == start_age:
			_age_opt.select(i)
			break
	_age_opt.disabled = not is_host

	var raw_diff: Variant = state.get("difficulty", 1)
	var diff_idx := 1
	if raw_diff is String:
		var ds := str(raw_diff).to_lower()
		diff_idx = 0 if ds == "easy" else (2 if ds == "hard" else 1)
	else:
		diff_idx = clampi(int(raw_diff), 0, 2)
	_diff_opt.select(diff_idx)
	_diff_opt.disabled = not is_host

	_reveal_check.set_pressed_no_signal(bool(state.get("reveal_map", false)))
	_reveal_check.disabled = not is_host

	var s_arr: Array = state.get("slots", [])
	var any_ai_on := false
	for i in range(_slot_cards.size()):
		var s: Dictionary = s_arr[i] if i < s_arr.size() else {}
		var ui: Dictionary = _slot_cards[i]
		var is_human := bool(s.get("is_human", int(s.get("peer_id", 0)) > 0))
		var is_slot_host := bool(s.get("is_host", i == 0 and is_human))
		var is_ai := bool(s.get("is_ai", false))
		var ai_enabled := bool(s.get("ai_enabled", is_ai))
		var civ_key := str(s.get("civ", CLAN_OPTIONS[i % CLAN_OPTIONS.size()]["key"]))
		var rdy := bool(s.get("ready", false))
		var pms := int(s.get("ping_ms", 0))
		var in_match_slot := (i < pc) or is_human

		if not is_human and in_match_slot and (is_ai or ai_enabled):
			any_ai_on = true

		var slot_panel: PanelContainer = ui["panel"]
		var clan_btn: Button = ui["clan_btn"]
		var kamon_tr: TextureRect = ui["kamon"]
		var badge_lbl: Label = ui["badge"]
		var name_lbl: Label = ui["name"]
		var civ_opt: OptionButton = ui["civ_opt"]
		var team_opt: OptionButton = ui["team_opt"]
		var ai_toggle: Button = ui["ai_toggle"]
		var status_lbl: Label = ui["status"]

		ui["civ_key"] = civ_key
		ui["active"] = in_match_slot and (is_human or ai_enabled or is_ai)
		ui["ai_enabled"] = ai_enabled or is_ai

		var cd := _get_clan_def(civ_key)
		var clan_col: Color = cd["color"] as Color

		if bool(ui["active"]):
			clan_btn.visible = true
			kamon_tr.texture = _load_icon(str(cd["icon"]))
			_style_slot_kamon_btn(clan_btn, clan_col, i == lteam)
			clan_btn.tooltip_text = "%s · %s\n%s" % [str(cd["name_en"] if Loc.is_en() else cd["name"]), str(cd["kanji"]), Loc.t("Нажмите, чтобы увидеть описание клана", "Click to view clan dossier")]
		else:
			clan_btn.visible = false

		badge_lbl.set_meta("_loc_dynamic", true)
		name_lbl.set_meta("_loc_dynamic", true)
		status_lbl.set_meta("_loc_dynamic", true)
		ai_toggle.set_meta("_loc_dynamic", true)

		if is_human:
			badge_lbl.text = Loc.t("ХОСТ", "HOST") if is_slot_host else Loc.t("ИГРОК", "PLAYER")
			badge_lbl.add_theme_color_override("font_color", Color(0.36, 0.92, 0.60) if i == lteam else COL_TEXT_GOLD)
			name_lbl.text = str(s.get("name", Loc.t("Игрок", "Player"))) + (Loc.t(" · Вы", " · You") if i == lteam else "")
			name_lbl.add_theme_color_override("font_color", COL_TEXT_WARM)
			ai_toggle.visible = false
			if is_slot_host:
				status_lbl.text = Loc.t("✓ Готов", "✓ Ready")
				status_lbl.add_theme_color_override("font_color", Color(0.34, 0.90, 0.54))
			else:
				status_lbl.text = ("%d ms" % pms if Loc.is_en() else "%d мс" % pms) if pms > 0 else (Loc.t("✓ В сети", "✓ Online") if rdy else Loc.t("● В сети", "● Online"))
				status_lbl.add_theme_color_override("font_color", Color(0.34, 0.90, 0.54))
			if i == lteam:
				_room_local_civ = civ_key
				slot_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.165, 0.132, 0.215, 0.98), clan_col, 2, 6, 5))
			else:
				slot_panel.add_theme_stylebox_override("panel", _panel_style(COL_BG_SLOT, COL_GOLD_SOFT, 1, 6, 5))
		elif in_match_slot and (is_ai or ai_enabled):
			badge_lbl.text = Loc.t("ИИ БОТ", "AI BOT")
			badge_lbl.add_theme_color_override("font_color", Color(0.66, 0.78, 0.96))
			var ai_name := str(s.get("name", ""))
			name_lbl.text = (Loc.translate_text(ai_name) if not ai_name.is_empty() else (Loc.t("Сёгунат ИИ %d", "Shogunate AI %d") % (i + 1)))
			name_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
			ai_toggle.visible = is_host
			ai_toggle.text = Loc.t("ИИ вкл", "AI On")
			_style_btn(ai_toggle, Color(0.22, 0.42, 0.32))
			status_lbl.text = Loc.t("✓ Бот", "✓ Bot")
			status_lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.90))
			slot_panel.add_theme_stylebox_override("panel", _panel_style(COL_BG_SLOT, COL_GOLD_SOFT, 1, 6, 5))
		elif in_match_slot:
			badge_lbl.text = Loc.t("ОТКРЫТ", "OPEN")
			badge_lbl.add_theme_color_override("font_color", Color(0.84, 0.72, 0.42))
			name_lbl.text = Loc.t("Ожидание игрока…", "Waiting for player…")
			name_lbl.add_theme_color_override("font_color", Color(0.68, 0.66, 0.72))
			ai_toggle.visible = is_host
			ai_toggle.text = Loc.t("+ ИИ", "+ AI")
			_style_btn(ai_toggle, Color(0.32, 0.26, 0.40))
			status_lbl.text = Loc.t("○ Ждёт", "○ Open")
			status_lbl.add_theme_color_override("font_color", Color(0.76, 0.66, 0.42))
			slot_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.115, 0.095, 0.155, 0.88), COL_GOLD_SOFT, 1, 6, 5))
		else:
			badge_lbl.text = Loc.t("ЗАКРЫТ", "CLOSED")
			badge_lbl.add_theme_color_override("font_color", Color(0.46, 0.44, 0.52))
			name_lbl.text = Loc.t("— Слот не участвует —", "— Slot Disabled —")
			name_lbl.add_theme_color_override("font_color", Color(0.48, 0.46, 0.54))
			ai_toggle.visible = false
			status_lbl.text = "—"
			status_lbl.add_theme_color_override("font_color", Color(0.48, 0.46, 0.54))
			slot_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.085, 0.135, 0.72), Color(0.38, 0.32, 0.24, 0.36), 1, 6, 5))

		_select_clan_by_key(civ_opt, civ_key)
		civ_opt.visible = bool(ui["active"])
		civ_opt.disabled = not (i == lteam or (is_host and (is_ai or ai_enabled)))
		var ally_id := i if is_dip else (clampi(int(ta_arr[i]), 0, MAX_LOBBY_SLOTS - 1) if i < ta_arr.size() else i)
		team_opt.select(ally_id)
		team_opt.visible = bool(ui["active"])
		team_opt.disabled = (not is_host) or is_dip

	_all_ai_enabled_cached = any_ai_on
	_toggle_ai_btn.set_meta("_loc_dynamic", true)
	_toggle_ai_btn.visible = is_host
	_toggle_ai_btn.text = Loc.t("Убрать ИИ ботов", "Disable AI Bots") if any_ai_on else Loc.t("Включить ИИ ботов", "Enable AI Bots")
	_style_btn(_toggle_ai_btn, Color(0.46, 0.32, 0.14) if any_ai_on else Color(0.20, 0.46, 0.34))

	_refresh_room_clan_selector()
	_refresh_room_clan_card_default()

	_launch_btn.visible = is_host
	var can_start := true
	if _nm != null and _nm.has_method("can_launch_match"):
		can_start = bool(_nm.can_launch_match())
	_launch_btn.disabled = not can_start
	_client_wait_lbl.visible = not is_host

	_syncing_ui = false
	_set_status("Комната %s активна · выберите клан или отправьте код друзьям." % rcode, Color(0.82, 0.92, 0.84))

	# One-time QA welcome chat message once live Render room is created
	if _qa_want_welcome_chat and not _qa_sent_chat and is_host:
		_qa_want_welcome_chat = false
		_qa_sent_chat = true
		if _nm != null and _nm.has_method("send_chat"):
			_nm.send_chat("Выбираем кланы перед битвой в долине Синсю!")


func _rebuild_open_rooms(rooms: Array) -> void:
	if _rooms_list_box == null:
		return
	for child in _rooms_list_box.get_children():
		if child != _rooms_empty_lbl:
			child.queue_free()

	_rooms_empty_lbl.visible = rooms.is_empty()
	for room in rooms:
		var r_code := str(room.get("roomCode", room.get("room_code", "ROOM")))
		var r_host := str(room.get("hostName", room.get("host_name", "Сёгун")))
		var r_hum := int(room.get("humanCount", room.get("players", 1)))
		var r_max := int(room.get("playerCount", room.get("max_players", 2)))
		var r_age := clampi(int(room.get("startingAge", room.get("starting_age", 1))), 1, 4)
		var r_started := bool(room.get("started", room.get("in_game", false)))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _panel_style(COL_BG_SLOT, COL_GOLD_SOFT, 1, 6, 8))
		_rooms_list_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var code_p := PanelContainer.new()
		code_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		code_p.add_theme_stylebox_override("panel", _panel_style(Color(0.26, 0.16, 0.08, 0.94), COL_GOLD, 1, 5, 5))
		row.add_child(code_p)

		var code_l := Label.new()
		code_l.text = r_code
		JapaneseUiTheme.style_ui_bold_label(code_l, 14, COL_TEXT_GOLD)
		code_p.add_child(code_l)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info_v)

		var rl := Label.new()
		rl.text = "Хост: %s" % r_host
		JapaneseUiTheme.style_ui_bold_label(rl, 14, COL_TEXT_WARM)
		info_v.add_child(rl)

		var sub := Label.new()
		sub.text = "%d/%d игроков  ·  Эпоха %s  ·  %s" % [r_hum, r_max, AGE_ROMAN[r_age - 1], "В бою" if r_started else "Открыта"]
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", COL_TEXT_MUTED)
		info_v.add_child(sub)

		var enter_btn := _make_btn("Войти" if not r_started else "В бою", Color(0.20, 0.52, 0.34), 96.0, 32.0)
		enter_btn.disabled = r_started
		enter_btn.pressed.connect(func() -> void: _join_cloud_room(r_code))
		row.add_child(enter_btn)


func _trigger_qa_cloud_room_create() -> void:
	if _nm == null or not _qa_pending_create:
		return
	_qa_pending_create = false
	if _nm.has_method("create_room"):
		_nm.create_room("Сёгун Тагир", _qa_pending_clan, 4, 1, "")


func _on_lobby_team_preset_selected(idx: int) -> void:
	if _syncing_ui or _nm == null:
		return
	var pc_need := 0
	var arr := PackedInt32Array([0, 1, 2, 3, 4, 5])
	match idx:
		1:
			pc_need = 4; arr = PackedInt32Array([0, 0, 1, 1, 4, 5])
		2:
			pc_need = 6; arr = PackedInt32Array([0, 0, 0, 1, 1, 1])
		3:
			pc_need = 3; arr = PackedInt32Array([0, 1, 1, 3, 4, 5])
		4:
			pc_need = 5; arr = PackedInt32Array([0, 0, 1, 1, 1, 5])
		5:
			pc_need = 6; arr = PackedInt32Array([0, 0, 1, 1, 2, 2])
		_:
			pass
	if _nm.has_method("set_team_alliances"):
		_nm.call("set_team_alliances", arr)
	if pc_need >= 2 and _nm.has_method("set_room_config"):
		var age := _age_opt.get_selected_id() if _age_opt != null else 1
		_nm.set_room_config(pc_need, age)


func _push_room_config() -> void:
	if _syncing_ui or _nm == null:
		return
	var pc := _players_opt.get_selected_id()
	var age := _age_opt.get_selected_id()
	if _nm.has_method("set_room_config"):
		_nm.set_room_config(pc, age)


func _on_create_room_pressed() -> void:
	if _nm == null:
		return
	_play_click()
	var pname := _create_name_edit.text.strip_edges()
	if pname.is_empty():
		pname = "Сёгун"
	var pc := _create_players_opt.get_selected_id()
	var age := _create_age_opt.get_selected_id()
	var custom_code := _create_code_edit.text.strip_edges().to_upper()
	if _chat_log != null:
		_chat_log.clear()
	_room_inspected_civ = ""
	_room_inspected_context = ""
	if _nm.has_method("create_room"):
		var use_dip: bool = (_create_dip_check != null and _create_dip_check.button_pressed)
		_nm.create_room(pname, _create_selected_civ, pc, age, custom_code, [], use_dip)
		_set_status("Создание онлайн-комнаты на Render…", Color(0.95, 0.85, 0.56))


func _on_join_by_code_pressed() -> void:
	var code := _join_code_edit.text.strip_edges().to_upper()
	if code.is_empty():
		_set_status("Введите код комнаты для подключения.", Color(0.96, 0.68, 0.36))
		return
	_join_cloud_room(code)


func _join_cloud_room(room_code: String) -> void:
	if _nm == null:
		return
	_play_click()
	var pname := _create_name_edit.text.strip_edges()
	if pname.is_empty():
		pname = "Даймё"
	if _chat_log != null:
		_chat_log.clear()
	_room_inspected_civ = ""
	_room_inspected_context = ""
	if _nm.has_method("join_room"):
		_nm.join_room(room_code.strip_edges().to_upper(), pname, _create_selected_civ)
		_set_status("Вход в комнату %s…" % room_code.to_upper(), Color(0.95, 0.85, 0.56))


func _on_refresh_rooms_pressed() -> void:
	_play_click()
	if _nm != null and _nm.has_method("request_rooms_list"):
		_nm.request_rooms_list()
		_set_status("Обновление списка комнат на сервере Render…", Color(0.82, 0.90, 0.96))


func _on_copy_code_pressed() -> void:
	if _current_room_code.is_empty():
		return
	_play_click()
	DisplayServer.clipboard_set(_current_room_code)
	_copy_code_btn.text = "✓ Код скопирован!"
	_copy_reset_timer = 1.8
	_set_status("Код комнаты %s скопирован — отправьте его друзьям!" % _current_room_code, Color(0.36, 0.92, 0.58))


func _on_room_clan_card_pressed(civ_key: String) -> void:
	_play_click()
	_room_local_civ = civ_key
	_room_inspected_civ = ""
	_room_inspected_context = ""
	_refresh_room_clan_selector()
	_update_clan_details_card(_room_clan_card, civ_key, "Ваш клан")
	if _nm != null:
		if _nm.has_method("set_local_civ"):
			_nm.set_local_civ(civ_key)
		elif _nm.has_method("set_local_clan"):
			_nm.set_local_clan(civ_key)


func _on_slot_civ_changed(slot_idx: int, item_idx: int) -> void:
	if _syncing_ui or _nm == null:
		return
	var key := str(CLAN_OPTIONS[clampi(item_idx, 0, CLAN_OPTIONS.size() - 1)]["key"])
	var lteam := int(_nm.get_local_team()) if _nm.has_method("get_local_team") else 0
	if slot_idx == lteam:
		_room_local_civ = key
		_room_inspected_civ = ""
		_room_inspected_context = ""
		if _nm.has_method("set_local_civ"):
			_nm.set_local_civ(key)
		elif _nm.has_method("set_local_clan"):
			_nm.set_local_clan(key)
		_refresh_room_clan_selector()
		_update_clan_details_card(_room_clan_card, key, "Ваш клан")
	elif _nm.has_method("is_net_host") and _nm.is_net_host():
		_room_inspected_civ = key
		_room_inspected_context = "Слот %d" % (slot_idx + 1)
		if _nm.has_method("set_slot_civ"):
			_nm.set_slot_civ(slot_idx, key)
		elif _nm.has_method("set_slot_clan"):
			_nm.set_slot_clan(slot_idx, key)
		_update_clan_details_card(_room_clan_card, key, _room_inspected_context)


func _on_slot_ai_toggle_pressed(slot_idx: int) -> void:
	if _nm == null or slot_idx < 0 or slot_idx >= _slot_cards.size():
		return
	_play_click()
	var cur_ai := bool(_slot_cards[slot_idx].get("ai_enabled", false))
	if _nm.has_method("set_slot_ai"):
		_nm.set_slot_ai(slot_idx, not cur_ai)


func _on_slot_inspect_pressed(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _slot_cards.size():
		return
	var ui: Dictionary = _slot_cards[slot_idx]
	if not bool(ui.get("active", false)):
		return
	_play_click()
	var civ_key := str(ui.get("civ_key", "oda"))
	var lteam := int(_nm.get_local_team()) if (_nm != null and _nm.has_method("get_local_team")) else 0
	if slot_idx == lteam:
		_room_inspected_civ = ""
		_room_inspected_context = ""
		_update_clan_details_card(_room_clan_card, civ_key, "Ваш клан")
	else:
		_room_inspected_civ = civ_key
		_room_inspected_context = "Слот %d" % (slot_idx + 1)
		_update_clan_details_card(_room_clan_card, civ_key, _room_inspected_context)


func _on_slot_hover_entered(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _slot_cards.size():
		return
	var ui: Dictionary = _slot_cards[slot_idx]
	if not bool(ui.get("active", false)):
		return
	var civ_key := str(ui.get("civ_key", "oda"))
	var lteam := int(_nm.get_local_team()) if (_nm != null and _nm.has_method("get_local_team")) else 0
	var tag := "Ваш клан" if slot_idx == lteam else ("Слот %d" % (slot_idx + 1))
	_update_clan_details_card(_room_clan_card, civ_key, tag)


func _on_room_clan_hover_exited() -> void:
	_refresh_room_clan_card_default()


func _on_launch_pressed() -> void:
	_play_click()
	if _nm != null and _nm.has_method("launch_match"):
		_nm.launch_match()


func _on_leave_room_pressed() -> void:
	_play_click()
	if _nm != null and _nm.has_method("leave_room"):
		_nm.leave_room(true)
		if _nm.has_method("request_rooms_list"):
			_nm.request_rooms_list()


func _on_close_pressed() -> void:
	_play_click()
	close_modal()


func _on_send_chat_pressed() -> void:
	if _nm == null or _chat_input == null:
		return
	var msg := _chat_input.text.strip_edges()
	if msg.is_empty():
		return
	_chat_input.clear()
	if _nm.has_method("send_chat"):
		_nm.send_chat(msg)


func _on_nm_cloud_connection_changed(connected: bool, status_text: String) -> void:
	_set_cloud_badge(connected, status_text)
	if connected:
		_set_status("Подключено к серверу Render — можно создать комнату или войти по коду.", Color(0.76, 0.94, 0.80))
		if _nm != null and _nm.has_method("request_rooms_list"):
			_nm.request_rooms_list()
		if _qa_pending_create:
			_trigger_qa_cloud_room_create()
	else:
		_set_status(status_text if not status_text.is_empty() else "Нет соединения с сервером Render.", Color(0.96, 0.72, 0.42))


func _on_nm_rooms_list_updated(rooms: Array) -> void:
	_rebuild_open_rooms(rooms)


func _on_nm_lobby_state_changed(state: Dictionary) -> void:
	_apply_lobby_state(state)


func _on_nm_chat_received(sender_name: String, sender_team: int, text: String, timestamp: String = "") -> void:
	if _chat_log == null:
		return
	var hex := "#e8c468"
	if sender_team >= 0 and sender_team < TEAM_BAR_COLORS.size():
		hex = "#" + TEAM_BAR_COLORS[sender_team].to_html(false)
	elif sender_team < 0:
		hex = "#9eb8d8"
	var safe_sender := sender_name.replace("[", "(").replace("]", ")")
	var safe_text := text.replace("[", "(").replace("]", ")")
	var ts := timestamp
	if ts.is_empty():
		var dt := Time.get_time_dict_from_system()
		ts = "%02d:%02d" % [int(dt.get("hour", 0)), int(dt.get("minute", 0))]
	_chat_log.append_text("[color=#8b8fa3][%s][/color] [color=%s][b]%s:[/b][/color] %s\n" % [ts, hex, safe_sender, safe_text])


func _on_nm_network_error(message: String) -> void:
	_set_status(message, Color(0.98, 0.46, 0.42))


func _on_nm_room_closed(reason: String) -> void:
	_set_status(reason if not reason.is_empty() else "Комната закрыта.", Color(0.96, 0.74, 0.38))


func _on_nm_match_launch(init_dict: Dictionary) -> void:
	visible = false
	match_started.emit(init_dict)


func _on_nm_telemetry_updated(stats: Dictionary) -> void:
	var ping := int(round(float(stats.get("rtt_ms", stats.get("cloud_ping_ms", 0.0)))))
	if ping > 0:
		_cloud_ping_ms = ping
		if _cloud_connected:
			_set_cloud_badge(true, "")
		_update_room_ping_label(ping)


func _update_room_ping_label(ping_ms: int) -> void:
	if _room_ping_lbl == null:
		return
	if ping_ms <= 0:
		_room_ping_lbl.text = "Render: В сети"
		_room_ping_lbl.add_theme_color_override("font_color", Color(0.34, 0.90, 0.56))
		return
	var qual := "Отлично" if ping_ms < 80 else ("Хорошо" if ping_ms < 160 else "Средне")
	var col := Color(0.34, 0.90, 0.56) if ping_ms < 80 else (Color(0.95, 0.80, 0.34) if ping_ms < 160 else Color(0.96, 0.46, 0.36))
	_room_ping_lbl.text = "Пинг: %d мс · %s" % [ping_ms, qual]
	_room_ping_lbl.add_theme_color_override("font_color", col)


func _set_status(msg: String, col: Color = Color(0.86, 0.90, 0.80)) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


# =============================================================================
# 4. CLAN LOOKUP, STANDALONE ICON LOADER & THEME HELPERS
# =============================================================================

func _has_clan_key(key: String) -> bool:
	var low := key.to_lower()
	for cd in CLAN_OPTIONS:
		if str(cd["key"]) == low:
			return true
	return false


func _get_clan_def(key: String) -> Dictionary:
	var low := key.to_lower()
	for cd in CLAN_OPTIONS:
		if str(cd["key"]) == low:
			return cd
	return CLAN_OPTIONS[0]


func _load_icon(rel_path: String) -> Texture2D:
	if rel_path.is_empty():
		return null
	if _icon_cache.has(rel_path):
		return _icon_cache[rel_path] as Texture2D

	var tex: Texture2D = null
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("load_icon"):
		tex = gs.load_icon(rel_path) as Texture2D
	if tex == null:
		var res_path := rel_path if rel_path.begins_with("res://") else ("res://assets/" + rel_path)
		if ResourceLoader.exists(res_path):
			tex = ResourceLoader.load(res_path) as Texture2D
	_icon_cache[rel_path] = tex
	return tex


func _make_clan_option() -> OptionButton:
	var opt := OptionButton.new()
	for i in range(CLAN_OPTIONS.size()):
		opt.add_item(str(CLAN_OPTIONS[i]["label"]), i)
	return opt


func _select_clan_by_key(opt: OptionButton, key: String) -> void:
	for i in range(CLAN_OPTIONS.size()):
		if str(CLAN_OPTIONS[i]["key"]) == key:
			opt.select(i)
			return
	opt.select(0)


func _make_washi_card_style(accent_border: Color, pad_x: int = 14, pad_y: int = 10) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = JapaneseUiTheme.COL_WASHI_CREAM
	st.border_color = accent_border
	st.set_border_width_all(2)
	st.border_width_top = 4
	st.set_corner_radius_all(8)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


func _recolor_portrait_border(frame: PanelContainer, border_col: Color) -> void:
	if frame == null:
		return
	var sb := frame.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		var dup := sb.duplicate() as StyleBoxFlat
		dup.border_color = border_col
		frame.add_theme_stylebox_override("panel", dup)


func _style_slot_kamon_btn(btn: Button, clan_col: Color, is_local: bool) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.955, 0.912, 0.818, 0.99)
	st.border_color = clan_col
	st.set_border_width_all(2 if is_local else 1)
	st.set_corner_radius_all(6)
	var hov := st.duplicate() as StyleBoxFlat
	hov.border_color = clan_col.lightened(0.22)
	hov.set_border_width_all(2)
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)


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
