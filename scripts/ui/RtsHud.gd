extends CanvasLayer
class_name RtsHud

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — AAA Sumi-Lacquer, Washi & Burnished Gold RTS HUD
# Design bar: Age of Empires IV clarity × Okami lacquer-gold-washi × Teenage Engineering precision
# - Floating Sumi-Lacquer Top Resource Pill Bar (framed dark ink icon badges, tabular readouts)
# - EMA-Smoothed Telemetry Overlay ([F3]) with warmup skip (zero fake cold-start FPS spikes)
# - Interactive Left Kitsune <-> Oni Karma Card (100/200/300/400 ticks + spaced framed emblems)
#   + Full Centered Scroll Modal ([K]) with Unlocked / Next Tier / Locked states
# - Symmetrical Bottom Baseline (220px):
#     * Bottom-Left:   Minimap Frame (220x220)
#     * Bottom-Center: Centered Lacquer Command Dock (880-920px):
#                      Left Card (304px): Portrait, full wrapped Name/Role, HP + Hero Mana/Lvl,
#                                         Stat Pills, ALWAYS-VISIBLE full Russian description
#                      Right Matrix (580px): Idle Macro Tools | Villager 4-Tab Segmented Build Deck
#                                            | Hero Skills [1-4] + Orders/Stances/Formations
#                                            | Building Train/Tech/Age/Rally/Garrison
#     * Bottom-Right:  Кисть Аматэрасу (220x220: [5] Цветение, [6] Гроза, [7] Вихрь + Spirit)
# - Training Sandbox Panel ([F2] collapse/expand, x1/x5 batch toggle, Delete/Karma/CD reset)
# - ZERO text truncation at 1920x1080 & 1440x900 · ZERO WASD / QE hotkey conflicts!
# =============================================================================

const AGE_META := {
	1: { "roman": "I",   "name": "Яёй",      "name_en": "Yayoi",    "kanji": "弥生", "icon": "icons/age_feudal.png" },
	2: { "roman": "II",  "name": "Хэйан",    "name_en": "Heian",    "kanji": "平安", "icon": "icons/age_heian.png" },
	3: { "roman": "III", "name": "Камакура", "name_en": "Kamakura", "kanji": "鎌倉", "icon": "icons/age_kamakura.png" },
	4: { "roman": "IV",  "name": "Сэнгоку",  "name_en": "Sengoku",  "kanji": "戦国", "icon": "icons/age_sengoku.png" },
}

const BUILD_CATEGORIES := [
	{
		"name": "Экономика",
		"name_en": "Economy",
		"keys": ["town_center", "tc", "house", "farm", "mill", "lumber_camp", "mining_camp", "market"],
	},
	{
		"name": "Армия",
		"name_en": "Military",
		"keys": ["dojo", "archery", "stable", "siege_workshop", "forge", "castle"],
	},
	{
		"name": "Оборона",
		"name_en": "Defense",
		"keys": ["watch_tower", "tower", "wall", "gate"],
	},
	{
		"name": "Духи",
		"name_en": "Spirits",
		"keys": ["shrine", "hero_altar", "demon_barracks"],
	},
]

const SANDBOX_UNIT_CATEGORIES := [
	{
		"name": "Воины",
		"name_en": "Warriors",
		"keys": ["villager", "ashigaru", "samurai", "yumi", "cavalry", "shinobi", "sohei", "teppo", "daimyo", "ozutsu", "ram_bomb_cart"],
	},
	{
		"name": "Кланы",
		"name_en": "Clans",
		"keys": ["oda_tanegashima", "takeda_akazonae", "tokugawa_hatamoto", "iga_jonin", "uesugi_yamabushi"],
	},
	{
		"name": "Герои",
		"name_en": "Heroes",
		"keys": ["hero_dzumamoto", "hero_shiro", "hero_onijutsu", "hero_tanzen", "hero_yukihime", "kansai_dragon", "terracotta_warrior"],
	},
	{
		"name": "Демоны",
		"name_en": "Demons",
		"keys": ["demon_akuryo", "demon_jorogumo", "demon_ondeko", "demon_suuiba"],
	},
	{
		"name": "Здания",
		"name_en": "Buildings",
		"is_buildings": true,
		"keys": [
			"town_center", "house", "farm", "mill", "lumber_camp", "mining_camp",
			"market", "forge", "dojo", "archery", "stable", "shrine",
			"hero_altar", "demon_barracks", "siege_workshop", "castle", "watch_tower", "wall", "gate",
		],
	},
]

const KITSUNE_MILESTONES := [
	{
		"tier": 500,
		"title": "+350 Золота, +15 к лимиту населения и 4 воина",
		"sub": "У усадьбы: 2 Ямабуси + 2 Самурая · запас кармы до 600; ниже 500 бонус пропадает, дарованные уходят к врагу",
		"tip": "Высший дар Богини Кицунэ (500 кармы):\n• Сразу даёт +350 Золота и 4 бесплатных элитных воина у Главной усадьбы (2 Ямабуси Уэсуги + 2 Самурая).\n• Увеличивает лимит населения клана на +15.\n• Карма копится с запасом до 600. Если карма Кицунэ опустится ниже 500 — +350 Золота и +15 к лимиту населения пропадут, а дарованные воины перейдут на сторону врага!",
	},
	{
		"tier": 400,
		"title": "+18% урон/броня и +2.5 HP/с",
		"sub": "Аура Света и +25% по демонам · ниже 400 отключается",
		"tip": "Аура Света (400 кармы Кицунэ):\n• Все ваши воины получают +18% к урону и броне, регенерацию +2.5 HP/с и +25% урона по демонам.\n• Если карма опустится ниже 400 — аура отключается.",
	},
	{
		"tier": 300,
		"title": "3 Монаха Сохэя в дар",
		"sub": "Появляются у усадьбы · ниже 300: переходят на сторону врага",
		"tip": "Дар Храма (300 кармы Кицунэ):\n• Сразу призывает 3 бесплатных Монахов Сохэев у Главной усадьбы.\n• Если карма опустится ниже 300 — дарованные монахи перейдут на сторону врага!",
	},
	{
		"tier": 200,
		"title": "+30% добыча и +10% защита",
		"sub": "Благодать урожая · ниже 200 отключается",
		"tip": "Благодать Урожая (200 кармы Кицунэ):\n• +30% к скорости добычи ресурсов и +10% к защите всех войск.\n• Если карма опустится ниже 200 — бонус отключается.",
	},
	{
		"tier": 100,
		"title": "+200 Риса и +180 Дерева",
		"sub": "Ниже 100: ресурсы изымаются обратно в долг",
		"tip": "Первое благословение (100 кармы Кицунэ):\n• Сразу добавляет +200 Риса и +180 Дерева в казну.\n• Если карма опустится ниже 100 — ресурсы изымаются обратно.",
	},
]

const ONI_MILESTONES := [
	{
		"tier": 500,
		"title": "+350 Золота, 3 демона в армию, лимит 15→20 (+2/вид)",
		"sub": "У усадьбы: Дзёрогумо, Ондэко и Суииба · лимит армии демонов 15→20 (+2 к лимиту каждого вида (5 → 7), если карма Они выше 500), запас до 600. Ниже 500: лимит 15 (лишние гибнут) и дарованные предают",
		"tip": "Высшая печать Демона Они (500 кармы):\n• Сразу даёт +350 Золота и 3 бесплатных элитных демона в армию у Главной усадьбы: Дзёрогумо, Ондэко и Суииба.\n• Повышает общий лимит армии демонов с 15 до 20 и даёт +2 к лимиту каждого вида (5 → 7), если карма Они выше 500.\n• Карма копится с запасом до 600. Если Карма Они опустится ниже 500 — золото изымут, лимит вернётся к 15 (новейшие демоны сверх 15 погибнут), а дарованные бонусные демоны перейдут на сторону врага!",
	},
	{
		"tier": 400,
		"title": "+24% урон демонам",
		"sub": "Кровавая мощь демонов · ниже 400 отключается",
		"tip": "Кровавая Мощь (400 кармы Они):\n• Все ваши демоны наносят на +24% больше урона.\n• Если карма опустится ниже 400 — усиление отключается.",
	},
	{
		"tier": 300,
		"title": "3 Багровых Самурая в дар",
		"sub": "Появляются у усадьбы · ниже 300: переходят на сторону врага",
		"tip": "Кровавый Обет (300 кармы Они):\n• Сразу призывает 3 бесплатных Самураев у Главной усадьбы.\n• Если карма опустится ниже 300 — дарованные самураи перейдут на сторону врага!",
	},
	{
		"tier": 200,
		"title": "Казармы Демонов · 鬼兵舎",
		"sub": "Открывает Казармы Демонов (лимит армии 15, по 5 вида) и +10% урона",
		"tip": "Врата Проклятых (200 кармы Они):\n• Открывает постройку Казарм Демонов (базовый лимит армии демонов: 15 всего, до 5 каждого вида) и даёт +10% к урону войск.",
	},
	{
		"tier": 100,
		"title": "+200 Золота и +140 Камня",
		"sub": "Ниже 100: ресурсы изымаются обратно в долг",
		"tip": "Дань Тьмы (100 кармы Они):\n• Сразу добавляет +200 Золота и +140 Камня в казну.\n• Если карма опустится ниже 100 — ресурсы изымаются обратно.",
	},
]

const SPEEDS := [1.0, 1.5, 2.0]

# Sumi-Lacquer, Washi Cream, Vermilion & Burnished Gold Palette
const COL_LACQUER := Color(0.068, 0.064, 0.072, 0.93)
const COL_LACQUER_DEEP := Color(0.044, 0.041, 0.047, 0.96)
const COL_LACQUER_CARD := Color(0.108, 0.100, 0.110, 0.94)
const COL_GOLD_LINE := Color(0.820, 0.678, 0.380, 0.88)
const COL_GOLD_SOFT := Color(0.820, 0.678, 0.380, 0.30)
const COL_GOLD_BRIGHT := Color(0.972, 0.855, 0.518, 1.0)
const COL_HEADING := Color(0.969, 0.937, 0.863, 1.0)
const COL_IVORY := Color(0.894, 0.859, 0.784, 1.0)
const COL_MUTED := Color(0.675, 0.631, 0.545, 1.0)
const COL_VERMILION := Color(0.769, 0.216, 0.180, 1.0)
const COL_VERMILION_BG := Color(0.340, 0.095, 0.090, 0.95)
const COL_KITSUNE := Color(0.961, 0.784, 0.310, 1.0)
const COL_ONI := Color(0.875, 0.227, 0.220, 1.0)
const COL_SPIRIT := Color(0.365, 0.882, 0.855, 1.0)
const COL_MANA := Color(0.245, 0.640, 0.955, 1.0)

# Resource Pill Colors (Wood brown, Food amber, Gold yellow, Stone slate)
const COL_RES_WOOD := Color(0.74, 0.52, 0.32, 1.0)
const COL_RES_FOOD := Color(0.95, 0.69, 0.29, 1.0)
const COL_RES_GOLD := Color(0.99, 0.84, 0.26, 1.0)
const COL_RES_STONE := Color(0.67, 0.75, 0.83, 1.0)

const HUD_H_MIN := 124.0
const HUD_H_MAX := 320.0
const HUD_H_DEFAULT := 196.0

var world: WorldController
var cam_input: RtsCameraInput

var _root: Control
var _minimap: MinimapView
var _settings_modal: SettingsModal

# Resizable bottom HUD shell & widgets
var _hud_bottom_height: float = HUD_H_DEFAULT
var _hud_resizing: bool = false
var _hud_resize_start_y: float = 0.0
var _hud_resize_start_h: float = HUD_H_DEFAULT
var _bottom_shell: VBoxContainer
var _resize_bar_row: HBoxContainer
var _resize_grip_lbl: Label
var _minimap_frame: PanelContainer
var _center_scroll_wrap: HBoxContainer
var _center_dock: PanelContainer
var _sel_pane: VBoxContainer
var _brush_card: PanelContainer
var _brush_medallions_row: HBoxContainer
var _brush_ring_controls: Array[Control] = []
var _brush_icon_frames: Array[PanelContainer] = []
var _brush_ring_rects: Array[TextureRect] = []
var _brush_sweep_controls: Array[Control] = []
var _brush_keys: Array[String] = ["bloom", "thunder", "gale", "sunrise"]
var _sunrise_tex_cache: ImageTexture = null
var _sunmo_btn: Button
var _sunmo_ring_rect: TextureRect
var _sunmo_icon_frame: PanelContainer
var _sunmo_sweep_ctrl: Control
var _sunmo_name_lbl: Label
var _sunmo_status_lbl: Label
var _sunmo_tex_cache: ImageTexture = null
var _prev_sunmo_peace_active: bool = false
var _sunmo_peace_pulse: float = 0.0
var _karma_modal: Control
var _karma_scroll_wrap: Control
var _karma_scroll_card: PanelContainer

# Top floating pill bar widgets
var _lbl_wood: Label
var _lbl_food: Label
var _lbl_gold: Label
var _lbl_stone: Label
var _lbl_pop: Label
var _demon_cap_pill: PanelContainer
var _demon_cap_pill_sb: StyleBoxFlat
var _lbl_demon_cap: Label
var _lbl_spirit: Label
var _torii_pill_btn: Button
var _torii_lbl: Label
var _torii_icon_ctrl: Control
var _torii_cycle_cursor: int = 0
var _torii_pulse_time: float = 0.0
var _torii_active_victory_team: int = -1
var _qa_sacred_preview_team: int = -1
var _qa_sacred_preview_timer: float = 0.0
var _lbl_era: Label
var _era_icon: TextureRect
var _lbl_timer: Label
var _btn_pause: Button
var _btn_speed: Button
var _btn_time: Button
var _last_time_phase_raw: String = ""
var _mp_pause_banner: PanelContainer
var _mp_pause_lbl: Label
var _net_ping_pill: PanelContainer
var _net_ping_lbl: Label
var _net_ping_accum: float = 0.0
var _speed_idx: int = 0
var _user_paused: bool = false

# In-Game Multiplayer [Enter] Chat Overlay (above Minimap)
var _chat_root: VBoxContainer
var _chat_log_panel: PanelContainer
var _chat_log: RichTextLabel
var _chat_input_panel: PanelContainer
var _chat_input: LineEdit
var _chat_fade_timer: float = 0.0
var _chat_msg_count: int = 0
var _nm_bound: Node = null

# Left interactive Karma Card widgets
var _karma_k_fill_mini: ColorRect
var _karma_o_fill_mini: ColorRect
var _karma_k_lbl_mini: Label
var _karma_o_lbl_mini: Label
var _karma_tier_lbl: Label

# Full Karma Modal widgets
var _karma_modal_title: Label
var _karma_modal_k_fill: ColorRect
var _karma_modal_o_fill: ColorRect
var _karma_k_plaques: Array[Dictionary] = []
var _karma_o_plaques: Array[Dictionary] = []

# Bottom-Right Celestial Brush card widgets
var _brush_spirit_lbl: Label
var _brush_spirit_bar: ProgressBar
var _brush_btns: Array[Button] = []
var _brush_status_lbls: Array[Label] = []

# Bottom-Center Selection & Rich Description Sub-Pane (304px)
var _sel_portrait_frame: PanelContainer
var _sel_portrait: TextureRect
var _sel_name_lbl: Label
var _sel_role_lbl: Label
var _sel_hp_wrap: Control
var _sel_hp_bar: ProgressBar
var _sel_hp_fill_sb: StyleBoxFlat
var _sel_hp_text: Label
var _sel_mana_wrap: Control
var _sel_mana_bar: ProgressBar
var _sel_mana_text: Label
var _sel_pills_row: HBoxContainer
var _sel_queue_box: VBoxContainer
var _sel_queue_lbl: Label
var _sel_queue_bar: ProgressBar
var _sel_desc_scroll: ScrollContainer
var _sel_desc_lbl: Label
var _sel_multi_box: VBoxContainer
var _sel_multi_summary: Label
var _sel_multi_grid: GridContainer
var _sel_multi_sig: String = ""
var _last_pills_sig: String = ""

# Bottom-Center Right Sub-Pane (~580px Categorized Command Matrix)
var _cmd_host: VBoxContainer
var _cmd_signature: String = ""
var _build_cat_idx: int = 0
var _mixed_show_orders: bool = false
var _idle_vill_cursor: int = 0
var _idle_vill_sub_lbl: Label
var _army_sub_lbl: Label
var _active_train_keys: Array[String] = []
var _active_train_bid: int = -1

# Live dynamic refs inside Military / Hero Command Deck
var _active_hero_id: int = -1
var _hero_skill_btns: Array[Button] = []
var _hero_skill_title_lbls: Array[Label] = []
var _hero_skill_cd_lbls: Array[Label] = []
var _hero_skill_icon_rects: Array[TextureRect] = []
var _hero_skill_sweeps: Array[ColorRect] = []
var _stance_btns: Array[Button] = []
var _formation_btns: Array[Button] = []
var _btn_stance_aggressive: Button = null
var _btn_stance_defensive: Button = null
var _btn_stance_stand: Button = null
var _btn_form_line: Button = null
var _btn_form_box: Button = null
var _btn_form_scatter: Button = null
var _btn_stealth: Button = null
var _btn_sunmo: Button = null
var _btn_commander: Button = null
var _local_unit_stance: Dictionary = {}
var _local_unit_formation: Dictionary = {}

# Lightweight HUD targeting sub-mode ("patrol" | "rally" | "")
var _hud_target_mode: String = ""
var _hud_target_bid: int = -1

# Training Sandbox Spawner widgets (STARTS COLLAPSED for 100% open sunlit battlefield!)
var _sandbox_toggle_btn: Button
var _sandbox_panel: PanelContainer
var _sandbox_expanded: bool = false
var _sandbox_team: int = 0
var _sandbox_batch_count: int = 1
var _sandbox_as_commander: bool = false
var _sandbox_cat_idx: int = 0
var _sandbox_ai_enabled: bool = false
var _sandbox_team_ally_btn: Button
var _sandbox_team_enemy_btn: Button
var _sandbox_batch_1_btn: Button
var _sandbox_batch_5_btn: Button
var _sandbox_cmd_btn: Button
var _sandbox_ai_btn: Button
var _sandbox_tab_btns: Array[Button] = []
var _sandbox_unit_grid: GridContainer
var _sandbox_hint_lbl: Label
var _sim_method_arities: Dictionary = {}

# Telemetry [F3] with EMA-smoothed FPS
var _perf_panel: PanelContainer
var _perf_lbl: Label
var _fps_warmup: float = 0.0
var _ema_fps: float = 60.0
var _ema_initialized: bool = false

# Banners, Interactive Per-Team Quest Scroll, Sunmo Ceasefire, Hover Tooltip & Victory Overlay
var _mode_banner: PanelContainer
var _mode_lbl: Label
var _sunmo_peace_banner: PanelContainer
var _sunmo_peace_lbl: Label
var _quest_banner: PanelContainer
var _quest_lbl: Label
var _quest_seal_frame: PanelContainer
var _quest_seal_lbl: Label
var _quest_speaker_lbl: Label
var _quest_title_lbl: Label
var _quest_body_lbl: Label
var _quest_accept_btn: Button
var _quest_focus_btn: Button
var _quest_close_btn: Button
var _active_dialog_id: int = -1
var _active_dialog_quest_id: int = -1
var _active_dialog_has_target: bool = false
var _active_dialog_target: Vector3 = Vector3.ZERO
var _local_dismissed_dialog_id: int = -1
var _last_rendered_dialog_sig: String = ""
var _quest_tracker_panel: PanelContainer
var _quest_tracker_toggle_btn: Button
var _quest_tracker_hdr_lbl: Label
var _quest_tracker_scroll: ScrollContainer
var _quest_tracker_list: VBoxContainer
var _market_fee_banner: PanelContainer
var _market_fee_lbl: Label
var _market_buy_sub_lbls: Dictionary = {}
var _market_sell_sub_lbls: Dictionary = {}
var _market_buy_btns: Dictionary = {}
var _market_sell_btns: Dictionary = {}
var _market_tribute_box: VBoxContainer = null
var _market_tribute_sig: String = ""

# Diplomacy UI controls & modals
var _dip_top_bar: HBoxContainer = null
var _dip_panel_btn: Button = null
var _dip_break_top_btn: Button = null
var _dip_council_modal: PanelContainer = null
var _dip_council_list: VBoxContainer = null
var _dip_council_selected: Dictionary = {}
var _dip_council_shown: bool = false
var _dip_panel: PanelContainer = null
var _dip_panel_list: VBoxContainer = null
var _dip_panel_sig: String = ""
var _dip_break_modal: PanelContainer = null
var _dip_break_body: Label = null
var _dip_break_picks: VBoxContainer = null
var _dip_break_target: int = -1
var _dip_betrayal_modal: PanelContainer = null
var _dip_betrayal_title: Label = null
var _dip_betrayal_body: Label = null
var _dip_betrayal_partner: int = -1
var _dip_betrayal_is_attacker: bool = false
var _dip_betrayal_yes_btn: Button = null
var _dip_betrayal_no_btn: Button = null
var _dip_offer_bar: PanelContainer = null
var _dip_offer_lbl: Label = null
var _dip_offer_from: int = -1
var _quest_tracker_expanded: bool = true
var _quest_tracker_sig: String = ""
var _quest_detail_panel: PanelContainer
var _quest_detail_seal_frame: PanelContainer
var _quest_detail_seal_lbl: Label
var _quest_detail_speaker_lbl: Label
var _quest_detail_title_lbl: Label
var _quest_detail_body_lbl: Label
var _quest_detail_progress_lbl: Label
var _quest_detail_reward_lbl: Label
var _quest_detail_accept_btn: Button
var _quest_detail_focus_btn: Button
var _quest_detail_selected_key: String = ""
var _quest_detail_entries: Dictionary = {}
var _quest_detail_active_pos: Vector3 = Vector3.ZERO
var _quest_detail_has_pos: bool = false
var _quest_detail_accept_qid: int = -1
var _quest_detail_is_torii: bool = false
var _journal_dialog_history: Dictionary = {}
var _hover_tooltip: PanelContainer
var _hover_dot: Panel
var _hover_dot_sb: StyleBoxFlat
var _hover_panel_sb: StyleBoxFlat
var _hover_title_lbl: Label
var _hover_sub_lbl: Label
var _hover_action_lbl: Label
var _hover_last_sig: String = ""
var _hover_screen_pos: Vector2 = Vector2.ZERO
var _hover_has_pos: bool = false
var _sacred_toast_panel: PanelContainer
var _sacred_toast_lbl: Label
var _sacred_toast_timer: float = 0.0
var _sacred_toast_duration: float = 4.5
var _victory_overlay: Control
var _victory_title: Label
var _victory_subtitle: Label
var _victory_stats: Label
var _calligraphy_banner: JapaneseUiTheme.CalligraphyBanner

# Live Hero & Idle Villager Quick-Select Strip (above Command Dock)
var _hero_quick_strip: HBoxContainer
var _quick_idle_btn: Button
var _quick_idle_badge: PanelContainer
var _quick_idle_badge_lbl: Label
var _quick_hero_host: HBoxContainer
var _quick_hero_sig: String = ""
var _quick_hero_cards: Dictionary = {}
var _hero_cycle_cursor: int = 0

# Calligraphic Event Banner Transition Trackers
var _banner_initialized: bool = false
var _prev_age: int = 1
var _prev_brush_cds: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _prev_kitsune_tier: int = 0
var _prev_oni_tier: int = 0
var _prev_sacred_victory_team: int = -1
var _prev_sacred_owners: Dictionary = {}
var _discovered_quest_keys: Dictionary = {}
var _pop_warn_flash_timer: float = 0.0
var _demolish_confirm_bid: int = -1
var _demolish_confirm_timer: float = 0.0
var _town_guard_btn: Button = null
var _sacred_owners_initialized: bool = false
var _treasures_claim_initialized: bool = false
var _prev_treasures_claimed: Dictionary = {}
var _announced_claimed_treasures: Dictionary = {}

var _ui_accum: float = 0.0
var _hud_visible: bool = true
var _perf_visible: bool = false
var _paused_by_modal: bool = false
var _last_hud_paused_state: int = -1
var _last_hud_age_rendered: int = -1

# Crisp 32x32 UI inline glyph cache (res://assets/icons/ui/ic_*.png)
var _ui_glyph_cache: Dictionary = {}

# Bespoke Anchored Smart Tooltip System (ABOVE hovered icons + inline icons, zero native clip)
var _smart_tip_host: Control
var _smart_tooltip_panel: PanelContainer
var _smart_tooltip_panel_sb: StyleBoxFlat
var _smart_tip_title_rtl: RichTextLabel
var _smart_tip_hk_panel: PanelContainer
var _smart_tip_hk_lbl: Label
var _smart_tip_divider: ColorRect
var _smart_tip_meta_rtl: RichTextLabel
var _smart_tip_status_lbl: Label
var _smart_tip_body_rtl: RichTextLabel
var _smart_tooltip_arrow: _SmartTooltipCaret
var _smart_tip_owner: Control = null
var _smart_tip_last_sig: String = ""
var _smart_tip_tween: Tween = null
var _smart_tip_node_added_bound: bool = false

# Collapsible Clan Dossier Popup & High-Utility Idle Clan Quick-Stats Panel
var _sel_portrait_btn: Button
var _clan_scroll_btn: Button
var _sel_clan_quick_box: VBoxContainer
var _clan_era_pill_lbl: Label
var _clan_karma_pill_lbl: Label
var _clan_quick_tc_val: Label
var _clan_quick_idle_val: Label
var _clan_quick_army_val: Label
var _clan_quick_torii_val: Label
var _clan_scroll_popup: PanelContainer
var _clan_popup_portrait: TextureRect
var _clan_popup_name_lbl: Label
var _clan_popup_sub_lbl: Label
var _clan_popup_desc_lbl: Label
var _clan_popup_bonuses_box: VBoxContainer
var _clan_popup_unit_panel: PanelContainer
var _clan_popup_unit_icon: TextureRect
var _clan_popup_unit_name: Label
var _clan_popup_unit_stats: Label
var _clan_popup_tween: Tween = null
var _clan_popup_civ_loaded: String = ""
var _is_idle_clan_view: bool = false

# Left-Side Camera Reset Control
var _karma_card_panel: PanelContainer
var _cam_reset_btn: Button
var _cam_reset_last_click_ms: int = 0

# Floating Building Placement Cursor Status Pill
var _build_cursor_pill: PanelContainer
var _build_cursor_pill_sb: StyleBoxFlat
var _build_pill_icon_lbl: Label
var _build_pill_status_lbl: Label
var _build_pill_sep: ColorRect
var _build_pill_cost_lbl: Label

# Minimap Tactical Alert Sonar Pings
var _minimap_ping_overlay: _MinimapPingOverlay
var _minimap_pings: Array[Dictionary] = []


func setup(p_world: WorldController, p_cam: RtsCameraInput) -> void:
	world = p_world
	cam_input = p_cam
	layer = 10

	_cache_sim_method_arities()

	# Restore persisted HUD bottom height & perf overlay visibility (default: 196px, perf OFF!)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		var saved_h: Variant = gs.get("hud_bottom_height")
		if saved_h != null:
			_hud_bottom_height = clampf(float(saved_h), HUD_H_MIN, HUD_H_MAX)
		elif Engine.has_meta("knk_hud_bottom_height"):
			_hud_bottom_height = clampf(float(Engine.get_meta("knk_hud_bottom_height")), HUD_H_MIN, HUD_H_MAX)
		var saved_perf: Variant = gs.get("show_perf_overlay")
		if saved_perf != null:
			_perf_visible = bool(saved_perf)
		elif Engine.has_meta("knk_show_perf"):
			_perf_visible = bool(Engine.get_meta("knk_show_perf"))

	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = JapaneseUiTheme.create_master_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_resource_pill_bar()
	_build_left_karma_card()
	_build_left_camera_reset_button()
	_build_bottom_resizable_shell()
	_build_clan_scroll_dossier_popup()
	_build_multiplayer_chat_overlay()
	_build_hero_and_clan_quick_strip()
	_build_telemetry_panel()
	_build_mode_and_quest_banners()

	_bind_network_manager()

	_calligraphy_banner = JapaneseUiTheme.create_calligraphy_banner()
	_root.add_child(_calligraphy_banner)

	if _is_training_mode():
		_build_training_sandbox_panel()

	_build_hover_tooltip()
	_build_build_cursor_pill()
	_build_karma_scroll_modal()
	_build_victory_overlay()
	_build_diplomacy_ui()
	_build_smart_tooltip_system()

	_settings_modal = SettingsModal.new(true)
	_settings_modal.closed.connect(_on_settings_closed)
	_settings_modal.return_to_menu_requested.connect(_on_return_to_menu)
	_settings_modal.restart_requested.connect(_on_restart_match)
	_settings_modal.reveal_map_toggled.connect(_on_reveal_toggled)
	_settings_modal.perf_overlay_toggled.connect(_set_perf_visibility)
	_settings_modal.hud_height_changed.connect(func(h: float) -> void: _set_hud_bottom_height(h, false))
	add_child(_settings_modal)

	if gs != null and gs.has_signal("perf_overlay_changed") and not gs.is_connected("perf_overlay_changed", _on_gs_perf_overlay_changed):
		gs.connect("perf_overlay_changed", _on_gs_perf_overlay_changed)
	if gs != null and gs.has_signal("language_changed") and not gs.is_connected("language_changed", _on_gs_language_changed):
		gs.connect("language_changed", _on_gs_language_changed)
	if cam_input.has_signal("toast_notice") and not cam_input.is_connected("toast_notice", _on_toast_notice):
		cam_input.connect("toast_notice", _on_toast_notice)
	if world.has_signal("toast_notice") and not world.is_connected("toast_notice", _on_toast_notice):
		world.connect("toast_notice", _on_toast_notice)
	if world.has_signal("tactical_ping") and not world.is_connected("tactical_ping", Callable(self, "_on_tactical_ping")):
		world.connect("tactical_ping", Callable(self, "_on_tactical_ping"))

	world.selection_changed.connect(_on_selection_changed)
	if world.has_signal("entity_inspected") and not world.is_connected("entity_inspected", _on_entity_inspected):
		world.connect("entity_inspected", _on_entity_inspected)
	if world.has_signal("hover_entity_changed") and not world.is_connected("hover_entity_changed", _on_hover_entity_changed):
		world.connect("hover_entity_changed", _on_hover_entity_changed)
	world.time_phase_changed.connect(_on_time_phase_changed)
	if not world.get_time_phase_name().is_empty():
		_on_time_phase_changed(world.get_time_phase_name())

	cam_input.mode_changed.connect(_on_mode_changed)
	cam_input.pause_requested.connect(toggle_pause_modal)
	cam_input.toggle_hud_requested.connect(_toggle_hud_visibility)
	cam_input.toggle_perf_requested.connect(_toggle_perf_visibility)
	if cam_input.has_signal("toggle_karma_requested"):
		cam_input.toggle_karma_requested.connect(toggle_karma_modal)
	if cam_input.has_signal("build_preview_changed") and not cam_input.is_connected("build_preview_changed", Callable(self, "_on_build_preview_changed")):
		cam_input.connect("build_preview_changed", Callable(self, "_on_build_preview_changed"))

	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_responsive_layout):
		vp.size_changed.connect(_update_responsive_layout)
	_set_hud_bottom_height(_hud_bottom_height, true)
	_set_perf_visibility(_perf_visible)

	_refresh_selection_and_commands(true)
	_refresh_hud_live()
	_install_smart_tooltip_interceptor()
	Loc.apply_to_tree(self)

	# QA CLI visual inspection flags (--open-karma / --open-pause)
	var open_pause_qa := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--open-pause":
			open_pause_qa = true
	if gs != null and bool(gs.get("qa_open_karma")):
		open_karma_modal()
	elif open_pause_qa:
		toggle_pause_modal()


func _exit_tree() -> void:
	_unbind_network_manager()
	if _smart_tip_node_added_bound:
		var tree := get_tree()
		if tree != null and tree.node_added.is_connected(_on_tree_node_added_tooltip_check):
			tree.node_added.disconnect(_on_tree_node_added_tooltip_check)
		_smart_tip_node_added_bound = false
	if cam_input != null and cam_input.has_signal("build_preview_changed") and cam_input.is_connected("build_preview_changed", Callable(self, "_on_build_preview_changed")):
		cam_input.disconnect("build_preview_changed", Callable(self, "_on_build_preview_changed"))
	if world != null and world.has_signal("tactical_ping") and world.is_connected("tactical_ping", Callable(self, "_on_tactical_ping")):
		world.disconnect("tactical_ping", Callable(self, "_on_tactical_ping"))
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("perf_overlay_changed") and gs.is_connected("perf_overlay_changed", _on_gs_perf_overlay_changed):
		gs.disconnect("perf_overlay_changed", _on_gs_perf_overlay_changed)


func _on_gs_language_changed(_lang: String) -> void:
	Loc.apply_to_tree(self)
	if _settings_modal != null and is_instance_valid(_settings_modal):
		Loc.apply_to_tree(_settings_modal)
	_cmd_signature = ""
	_last_pills_sig = ""
	_sel_multi_sig = ""
	_smart_tip_last_sig = ""
	_clan_popup_civ_loaded = ""
	if not _last_time_phase_raw.is_empty():
		_on_time_phase_changed(_last_time_phase_raw)
	if _sandbox_toggle_btn != null and is_instance_valid(_sandbox_toggle_btn):
		_sandbox_toggle_btn.text = Loc.t("Песочница ▾", "Sandbox ▾") if _sandbox_expanded else Loc.t("Песочница ▸", "Sandbox ▸")
	if _sandbox_ai_btn != null and is_instance_valid(_sandbox_ai_btn):
		_sandbox_ai_btn.text = Loc.t("ИИ: Вкл", "AI: On") if _sandbox_ai_enabled else Loc.t("ИИ: Выкл", "AI: Off")
	if _sandbox_tab_btns.size() == SANDBOX_UNIT_CATEGORIES.size():
		for ci in range(_sandbox_tab_btns.size()):
			var cat: Dictionary = SANDBOX_UNIT_CATEGORIES[ci]
			_sandbox_tab_btns[ci].text = Loc.meta_name(cat)
	if _sandbox_panel != null and is_instance_valid(_sandbox_panel):
		_rebuild_sandbox_unit_grid()
	_refresh_hud_live()
	_refresh_selection_and_commands(true)
	_refresh_network_ping_pill()
	if _smart_tooltip_panel != null and _smart_tooltip_panel.visible and _smart_tip_owner != null and is_instance_valid(_smart_tip_owner):
		_show_smart_tooltip_for(_smart_tip_owner)


func _process(delta: float) -> void:
	if world == null:
		return

	# Smoothly fade multiplayer chat history when chat input is closed and idle
	if _chat_log_panel != null and _chat_root != null and _chat_root.visible:
		if is_chat_focused():
			_chat_log_panel.modulate.a = 1.0
		elif _chat_fade_timer > 0.0:
			_chat_fade_timer = maxf(0.0, _chat_fade_timer - delta)
			_chat_log_panel.modulate.a = 1.0 if _chat_fade_timer > 2.0 else clampf(_chat_fade_timer * 0.5, 0.0, 1.0)
		elif _chat_msg_count == 0:
			_chat_log_panel.modulate.a = 0.0

	# Smooth pulsing glow on Top-Bar Sacred Torii Pill while Ascension countdown is active
	if _torii_pill_btn != null and _torii_pill_btn.visible and _torii_active_victory_team >= 0:
		_torii_pulse_time += minf(delta, 0.05)
		var pulse := 0.5 + 0.5 * sin(_torii_pulse_time * 5.6)
		var is_local_asc := (_torii_active_victory_team == world.local_team)
		var tint := Color(1.0 + 0.14 * pulse, 0.94 + 0.10 * pulse, 0.78 + 0.12 * pulse, 1.0) if is_local_asc else Color(1.0 + 0.22 * pulse, 0.72 + 0.16 * pulse, 0.70 + 0.14 * pulse, 1.0)
		_torii_pill_btn.modulate = tint
	elif _torii_pill_btn != null and _torii_pill_btn.modulate != Color.WHITE:
		_torii_pill_btn.modulate = Color.WHITE

	# Luminous Sunmo Ceasefire Top Banner subtle golden pulse + clean vertical banner stacking
	var sunmo_active_banner: bool = (_sunmo_peace_banner != null and _sunmo_peace_banner.visible)
	if sunmo_active_banner:
		_sunmo_peace_pulse += minf(delta, 0.05)
		var spulse := 0.5 + 0.5 * sin(_sunmo_peace_pulse * 3.4)
		_sunmo_peace_banner.modulate = Color(1.0 + 0.04 * spulse, 1.0 + 0.03 * spulse, 0.96 + 0.04 * spulse, 1.0)
	var mode_top: float = 114.0 if sunmo_active_banner else 72.0
	if _mode_banner != null and absf(_mode_banner.offset_top - mode_top) > 0.5:
		_mode_banner.offset_top = mode_top
		_mode_banner.offset_bottom = mode_top + 36.0

	# Non-blocking Tactical Sacred Reward Toast fade & clean vertical placement
	if _sacred_toast_panel != null and _sacred_toast_panel.visible:
		_sacred_toast_timer = maxf(0.0, _sacred_toast_timer - delta)
		var top_y: float = 74.0
		if sunmo_active_banner:
			top_y += 42.0
		if _mode_banner != null and _mode_banner.visible:
			top_y += 40.0
		_sacred_toast_panel.offset_top = top_y
		_sacred_toast_panel.offset_bottom = top_y + 36.0
		if _sacred_toast_timer <= 0.0:
			_sacred_toast_panel.visible = false
		else:
			_sacred_toast_panel.modulate.a = clampf(_sacred_toast_timer / 0.65, 0.0, 1.0) if _sacred_toast_timer < 0.65 else 1.0

	# Population warning red pulse & Town Guard live cooldown label
	if _pop_warn_flash_timer > 0.0:
		_pop_warn_flash_timer = maxf(0.0, _pop_warn_flash_timer - delta)
		if _lbl_pop != null:
			var pulse_w := 0.5 + 0.5 * sin(_pop_warn_flash_timer * 14.0)
			_lbl_pop.add_theme_color_override("font_color", Color(1.0, 0.24, 0.22).lerp(Color(1.0, 0.85, 0.45), pulse_w * 0.35))
			if _pop_warn_flash_timer <= 0.0:
				_lbl_pop.add_theme_color_override("font_color", COL_HEADING)
	if _demolish_confirm_timer > 0.0:
		_demolish_confirm_timer = maxf(0.0, _demolish_confirm_timer - delta)
		if _demolish_confirm_timer <= 0.0:
			_demolish_confirm_bid = -1
	if _town_guard_btn != null and is_instance_valid(_town_guard_btn) and world != null:
		var lp_tg := world.get_local_player_dict()
		var tg_cd := float(lp_tg.get("town_guard_cd", 0.0))
		var cd_lbl: Label = _town_guard_btn.get_meta("_tg_badge", null) as Label
		var cd_dim: ColorRect = _town_guard_btn.get_meta("_tg_dim", null) as ColorRect
		if tg_cd > 0.5:
			var mins := int(tg_cd) / 60
			var secs := int(tg_cd) % 60
			if cd_lbl != null:
				cd_lbl.text = "%d:%02d" % [mins, secs]
				cd_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.48))
			if cd_dim != null:
				cd_dim.visible = true
			_town_guard_btn.disabled = true
		else:
			if cd_lbl != null:
				cd_lbl.text = "×6"
				cd_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.70))
			if cd_dim != null:
				cd_dim.visible = false
			_town_guard_btn.disabled = false
	if _btn_commander != null and is_instance_valid(_btn_commander) and world != null:
		_update_commander_building_btn_live(world.get_local_player_dict())

	# Keep Active Quest Tracker smoothly docked below Quest Scroll Panel
	_reposition_quest_tracker()

	# Crisp 60+ FPS cursor-tracking Contextual Hover Tooltip
	_update_hover_tooltip_live()

	# Guard bespoke Smart Tooltip (intercepts any late tooltip_text & hides if invalid/left)
	_poll_smart_tooltip_guard()

	# Keep floating build placement pill synced cleanly with active build mode
	if _build_cursor_pill != null and _build_cursor_pill.visible:
		var in_build_m: bool = (
			_hud_visible
			and cam_input != null
			and cam_input.input_mode == RtsCameraInput.InputMode.BUILD
		)
		if not in_build_m:
			_hide_build_cursor_pill()

	# 1 Hz live Ping Pill refresh in multiplayer matches
	if _net_ping_pill != null and _net_ping_pill.visible:
		_net_ping_accum += delta
		if _net_ping_accum >= 1.0:
			_net_ping_accum = 0.0
			_refresh_network_ping_pill()

	# EMA-smoothed FPS counter after 0.5s warmup (eliminates fake FPS: 1/10/14 startup spikes)
	_fps_warmup += delta
	if _fps_warmup >= 0.5:
		var inst_fps: float = clampf(1.0 / maxf(delta, 0.0001), 1.0, 500.0)
		if not _ema_initialized:
			_ema_fps = inst_fps
			_ema_initialized = true
		else:
			_ema_fps = lerpf(_ema_fps, inst_fps, 0.08)

	_ui_accum += delta
	if _ui_accum < 0.14:
		return
	_ui_accum = 0.0
	_refresh_hud_live()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_hide_smart_tooltip()
			if _clan_scroll_popup != null and _clan_scroll_popup.visible:
				var p_pos := mb.global_position
				var inside_popup := _clan_scroll_popup.get_global_rect().has_point(p_pos)
				var inside_crest := (_sel_portrait_btn != null and _sel_portrait_btn.visible and _sel_portrait_btn.get_global_rect().has_point(p_pos))
				var inside_btn := (_clan_scroll_btn != null and _clan_scroll_btn.visible and _clan_scroll_btn.get_global_rect().has_point(p_pos))
				if not inside_popup and not inside_crest and not inside_btn:
					_close_clan_scroll_popup()


func _unhandled_input(event: InputEvent) -> void:
	if world == null or cam_input == null:
		return

	# Handle HUD-owned world targeting sub-modes (Patrol [P] and Rally Point [R])
	if not _hud_target_mode.is_empty():
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var hit: Vector3 = _raycast_world_ground(mb.position)
				if _hud_target_mode == "patrol" and not world.selected_unit_ids.is_empty():
					_cmd_patrol(world.selected_unit_ids, hit.x, hit.z)
					_play_click()
				elif _hud_target_mode == "rally" and _hud_target_bid >= 0:
					_cmd_set_rally_point(_hud_target_bid, hit.x, hit.z)
					_play_click()
				_cancel_hud_target_mode()
				get_viewport().set_input_as_handled()
				return
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				_cancel_hud_target_mode()
				get_viewport().set_input_as_handled()
				return
		elif event is InputEventKey:
			var ke_cancel := event as InputEventKey
			if ke_cancel.pressed and not ke_cancel.echo and ke_cancel.keycode == KEY_ESCAPE:
				_cancel_hud_target_mode()
				get_viewport().set_input_as_handled()
				return

	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.ctrl_pressed or ke.alt_pressed:
		return

	var k: int = ke.keycode

	# Multiplayer [Enter] Chat toggle / close-on-Esc (blocks ALL gameplay hotkeys while typing!)
	if is_chat_focused():
		if k == KEY_ESCAPE:
			_close_chat_input()
			get_viewport().set_input_as_handled()
		return
	if (k == KEY_ENTER or k == KEY_KP_ENTER) and _is_net_in_game():
		if (_karma_modal == null or not _karma_modal.visible) and (_settings_modal == null or not _settings_modal.visible):
			_open_chat_input()
			get_viewport().set_input_as_handled()
			return

	# Training Sandbox collapse/expand on [F2] (consumed so it never cycles graphics preset in Training!)
	if k == KEY_F2 and _is_training_mode():
		_toggle_sandbox_panel()
		get_viewport().set_input_as_handled()
		return

	# Do not trigger tactical hotkeys while a modal overlay is open
	if (_karma_modal != null and _karma_modal.visible) or (_settings_modal != null and _settings_modal.visible):
		return

	# Global RTS macro hotkeys (ZERO conflicts with WASD pan and QE orbit!)
	if k == KEY_PERIOD:
		_macro_select_idle_villager()
		get_viewport().set_input_as_handled()
		return
	elif k == KEY_COMMA:
		_macro_select_all_military()
		get_viewport().set_input_as_handled()
		return
	elif k == KEY_H:
		_macro_jump_to_town_center()
		get_viewport().set_input_as_handled()
		return
	elif k == KEY_F4:
		_macro_jump_to_hero()
		get_viewport().set_input_as_handled()
		return
	elif k == KEY_U:
		_try_cast_sunmo_gift()
		get_viewport().set_input_as_handled()
		return

	# Selected unit tactical orders: F (Attack-Move), P (Patrol), X (Stop), Z (Hold Ground — V reserved for Sunrise Brush!)
	if not world.selected_unit_ids.is_empty():
		var first_rec := world.get_unit_record(world.selected_unit_ids[0])
		if not first_rec.is_empty() and int(first_rec.get("team", -1)) == world.local_team:
			if k == KEY_F:
				_start_attack_move_mode()
				get_viewport().set_input_as_handled()
				return
			elif k == KEY_P:
				_start_patrol_mode()
				get_viewport().set_input_as_handled()
				return
			elif k == KEY_X:
				_issue_stop_command()
				_play_click()
				get_viewport().set_input_as_handled()
				return
			elif k == KEY_Z:
				_issue_hold_position_command()
				_play_click()
				get_viewport().set_input_as_handled()
				return
			elif k == KEY_B:
				var has_cart := false
				for suid in world.selected_unit_ids:
					var srec := world.get_unit_record(suid)
					if not srec.is_empty() and int(srec.get("team", -1)) == world.local_team and int(srec.get("kind", -1)) == 32:
						has_cart = true
						break
				if has_cart:
					_cmd_detonate_cart(world.selected_unit_ids)
					_play_click()
					get_viewport().set_input_as_handled()
					return

	# Selected building hotkeys: [R] Rally Point, [1..4] Train unit slot (only when no units selected!)
	if world.selected_building_id >= 0 and world.selected_unit_ids.is_empty():
		var brec := world.get_building_record(world.selected_building_id)
		if not brec.is_empty() and int(brec.get("team", -1)) == world.local_team:
			if k == KEY_R:
				_start_rally_point_mode(world.selected_building_id)
				get_viewport().set_input_as_handled()
				return
			var train_slot: int = -1
			if k == KEY_1:
				train_slot = 0
			elif k == KEY_2:
				train_slot = 1
			elif k == KEY_3:
				train_slot = 2
			elif k == KEY_4:
				train_slot = 3
			if train_slot >= 0 and train_slot < _active_train_keys.size() and _active_train_bid == world.selected_building_id:
				_cmd_train(_active_train_bid, _active_train_keys[train_slot])
				_play_click()
				get_viewport().set_input_as_handled()
				return


func _set_hud_bottom_height(new_h: float, sync_settings: bool = true) -> void:
	_hud_bottom_height = clampf(round(new_h), HUD_H_MIN, HUD_H_MAX)
	Engine.set_meta("knk_hud_bottom_height", _hud_bottom_height)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		if gs.has_method("set_hud_bottom_height"):
			gs.call("set_hud_bottom_height", _hud_bottom_height)
		elif gs.get("hud_bottom_height") != null:
			gs.set("hud_bottom_height", _hud_bottom_height)
	if sync_settings and _settings_modal != null and _settings_modal.has_method("set_hud_height_external"):
		_settings_modal.set_hud_height_external(_hud_bottom_height)
	_update_responsive_layout()
	if world != null and not _cmd_signature.is_empty():
		_refresh_selection_and_commands(true)


func _update_responsive_layout() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var sz: Vector2 = vp.get_visible_rect().size
	if sz.x <= 10.0 or sz.y <= 10.0:
		return

	var h: float = clampf(_hud_bottom_height, HUD_H_MIN, HUD_H_MAX)
	var grip_h: float = 24.0
	var bottom_pad: float = 10.0

	# Unified Resizable Bottom Shell (12px safe inset -> ZERO clipping at 1280x720, 1920x1080, 2055x1080, 2560x1440!)
	if _bottom_shell != null:
		_bottom_shell.offset_left = 12.0
		_bottom_shell.offset_right = -12.0
		_bottom_shell.offset_bottom = -bottom_pad
		_bottom_shell.offset_top = -(bottom_pad + h + grip_h)

	# Responsive Square Minimap Scroll
	var map_side: float = clampf(h, 124.0, minf(248.0, sz.x * 0.175))
	if _minimap_frame != null:
		_minimap_frame.custom_minimum_size = Vector2(map_side, h)

	# Responsive 5-Medallion Celestial Brush + Goddess Sunmo Inkwell Width + Enso Scale (1280x720..4K)
	var brush_w: float = clampf(h * 2.12, 324.0, minf(446.0, sz.x * 0.295))
	if _brush_card != null:
		_brush_card.custom_minimum_size = Vector2(brush_w, h)
	var ring_sz: float = clampf(minf(h * 0.30, (brush_w - 58.0) * 0.19), 42.0, 60.0)
	var icon_sz: float = clampf(ring_sz - 12.0, 30.0, 48.0)
	for rc in _brush_ring_controls:
		if is_instance_valid(rc):
			rc.custom_minimum_size = Vector2(ring_sz, ring_sz)
	for ifr in _brush_icon_frames:
		if is_instance_valid(ifr):
			ifr.custom_minimum_size = Vector2(icon_sz, icon_sz)
	if is_instance_valid(_sunmo_btn):
		_sunmo_btn.custom_minimum_size = Vector2(ring_sz, ring_sz)
	if is_instance_valid(_sunmo_icon_frame):
		_sunmo_icon_frame.custom_minimum_size = Vector2(icon_sz, icon_sz)

	# Responsive Center Command Scroll Selection Pane & Portrait Scaling
	if _sel_pane != null:
		var sel_w: float = clampf((sz.x - map_side - brush_w - 96.0) * 0.34, 218.0, 316.0)
		_sel_pane.custom_minimum_size = Vector2(sel_w, 0.0)
	if _sel_portrait_frame != null:
		var p_sz: float = clampf(h * 0.34, 50.0, 72.0)
		_sel_portrait_frame.custom_minimum_size = Vector2(p_sz, p_sz)

	# Hero & Idle Villager Medallion Strip floats cleanly right above the drag handle!
	if _hero_quick_strip != null:
		var strip_half: float = clampf((sz.x - map_side - brush_w - 96.0) * 0.5, 280.0, 480.0)
		_hero_quick_strip.offset_left = -strip_half
		_hero_quick_strip.offset_right = strip_half
		_hero_quick_strip.offset_bottom = -(bottom_pad + h + grip_h + 6.0)
		_hero_quick_strip.offset_top = -(bottom_pad + h + grip_h + 60.0)

	# Karma Scroll Modal responsive sizing (always fits cleanly with carved scroll rollers!)
	if _karma_scroll_card != null:
		var mw: float = clampf(sz.x - 120.0, 820.0, 1080.0)
		var mh: float = clampf(sz.y - 84.0, 580.0, 720.0)
		_karma_scroll_card.custom_minimum_size = Vector2(mw, mh)

	# Keep Training Sandbox Panel clear of top ribbon (70px) and dynamic bottom HUD
	if _sandbox_panel != null:
		var avail_h: float = clampf(sz.y - (bottom_pad + h + grip_h + 124.0), 260.0, 500.0)
		_sandbox_panel.offset_bottom = 110.0 + avail_h

	# Keep multiplayer [Enter] Chat cleanly above the resizable Minimap
	if _chat_root != null:
		var chat_x: float = 136.0 if sz.y < 960.0 else 12.0
		var chat_bot: float = -(bottom_pad + h + grip_h + 12.0)
		_chat_root.offset_left = chat_x
		_chat_root.offset_right = chat_x + 360.0
		_chat_root.offset_bottom = chat_bot
		_chat_root.offset_top = chat_bot - 124.0

	# Shift incoming Private Quest Dialog Scroll cleanly if Training Sandbox occupies top-right
	var q_right: float = -12.0
	if _is_training_mode():
		q_right = -516.0 if (_sandbox_panel != null and _sandbox_panel.visible) else -192.0
	var q_width: float = clampf(sz.x * 0.24, 320.0, 368.0)
	if _quest_banner != null:
		_quest_banner.offset_left = q_right - q_width
		_quest_banner.offset_right = q_right
		_quest_banner.custom_minimum_size = Vector2(q_width, 0.0)

	# Left-Side Camera Reset Button: aligned seamlessly above Left Karma Card (never overlaps top bar!)
	var karma_top_y: float = sz.y * 0.5 - 182.0
	var cam_h: float = 36.0
	var cam_top: float = maxf(74.0, karma_top_y - cam_h - 8.0)
	if _cam_reset_btn != null:
		_cam_reset_btn.offset_left = 12.0
		_cam_reset_btn.offset_right = 136.0
		_cam_reset_btn.offset_top = cam_top
		_cam_reset_btn.offset_bottom = cam_top + cam_h

	# Top-Left Persistent Quest Journal: anchored at TOP-LEFT (12, 66, w=268), strictly above Camera Reset & Karma Card!
	if _quest_tracker_panel != null:
		var j_w: float = 268.0
		_quest_tracker_panel.offset_left = 12.0
		_quest_tracker_panel.offset_right = 12.0 + j_w
		_quest_tracker_panel.offset_top = 66.0
		_quest_tracker_panel.custom_minimum_size = Vector2(j_w, 0.0)
		var max_journal_h: float = clampf(cam_top - 66.0 - 8.0, 128.0, 236.0)
		if _quest_tracker_scroll != null:
			_quest_tracker_scroll.custom_minimum_size = Vector2(0.0, 0.0)
			_quest_tracker_scroll.set_meta("_max_scroll_h", maxf(84.0, max_journal_h - 44.0))
	if _quest_detail_panel != null:
		var det_w: float = clampf(sz.x * 0.24, 308.0, 344.0)
		_quest_detail_panel.offset_left = 288.0
		_quest_detail_panel.offset_right = 288.0 + det_w
		_quest_detail_panel.offset_top = 66.0
		_quest_detail_panel.custom_minimum_size = Vector2(det_w, 0.0)
	_reposition_quest_tracker()

	if _clan_scroll_popup != null and _clan_scroll_popup.visible:
		call_deferred("_position_clan_scroll_popup")


# =============================================================================
# 1. Sumi-Lacquer, Washi & Gold Style Builders
# =============================================================================

func _make_lacquer_style(
	bg: Color = COL_LACQUER,
	border: Color = COL_GOLD_LINE,
	radius: int = 7,
	border_w: int = 1,
	pad_x: int = 10,
	pad_y: int = 8
) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


func _apply_button_styles(
	b: Button,
	bg: Color = COL_LACQUER_CARD,
	border: Color = COL_GOLD_SOFT,
	radius: int = 6,
	border_w: int = 1,
	pad_x: int = 8,
	pad_y: int = 4,
	active: bool = false
) -> void:
	var base_bg: Color = bg
	var base_border: Color = border
	if active:
		base_bg = Color(0.275, 0.215, 0.095, 0.97)
		base_border = COL_GOLD_BRIGHT
		border_w = maxi(border_w, 2)

	var st := _make_lacquer_style(base_bg, base_border, radius, border_w, pad_x, pad_y)
	b.add_theme_stylebox_override("normal", st)

	var hov := st.duplicate() as StyleBoxFlat
	hov.bg_color = base_bg.lightened(0.10)
	hov.border_color = COL_GOLD_BRIGHT
	b.add_theme_stylebox_override("hover", hov)

	var prs := st.duplicate() as StyleBoxFlat
	prs.bg_color = base_bg.darkened(0.12)
	prs.border_color = COL_GOLD_BRIGHT
	b.add_theme_stylebox_override("pressed", prs)

	var foc := hov.duplicate() as StyleBoxFlat
	b.add_theme_stylebox_override("focus", foc)

	var dis := _make_lacquer_style(Color(0.062, 0.058, 0.066, 0.72), Color(0.32, 0.29, 0.25, 0.36), radius, 1, pad_x, pad_y)
	b.add_theme_stylebox_override("disabled", dis)

	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_color_override("font_color", COL_GOLD_BRIGHT if active else COL_IVORY)
	b.add_theme_color_override("font_hover_color", COL_HEADING)
	b.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)
	b.add_theme_color_override("font_disabled_color", Color(0.50, 0.46, 0.41, 0.72))
	JapaneseUiTheme.attach_button_juice(b, 1.025, 0.975)


func _load_icon(icon_path: String) -> Texture2D:
	if icon_path.is_empty():
		return null
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("load_icon"):
		return gs.load_icon(icon_path) as Texture2D
	var full: String = icon_path
	if not full.begins_with("res://"):
		full = ("res://assets/" + full) if full.begins_with("icons/") else ("res://assets/icons/" + full)
	if ResourceLoader.exists(full):
		return ResourceLoader.load(full) as Texture2D
	return null


func _make_icon_rect(icon_path: String, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not icon_path.is_empty():
		var tex := _load_icon(icon_path)
		if tex != null:
			tr.texture = tex
	return tr


func _make_ink_icon_badge(
	icon_path: String,
	badge_sz: float = 44.0,
	icon_sz: float = 38.0,
	border_col: Color = COL_GOLD_LINE,
	is_circle: bool = false,
	dimmed: bool = false
) -> Dictionary:
	# Authentic warm aged washi woodblock print portrait medallion (eliminates harsh white icon stickers!)
	var tex := _load_icon(icon_path) if not icon_path.is_empty() else null
	return JapaneseUiTheme.make_woodblock_portrait(tex, badge_sz, icon_sz, border_col, is_circle, dimmed)


func _make_compact_btn(
	label: String,
	icon_path: String = "",
	min_sz: Vector2 = Vector2(76, 32),
	accent: Color = COL_LACQUER_CARD,
	font_sz: int = 13,
	active: bool = false,
	allow_clip: bool = false
) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = min_sz
	b.clip_contents = true
	b.clip_text = allow_clip
	if allow_clip:
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not icon_path.is_empty():
		var tex := _load_icon(icon_path)
		if tex != null:
			b.icon = tex
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_apply_button_styles(b, accent, COL_GOLD_LINE if active else COL_GOLD_SOFT, 6, 1, 10, 4, active)
	var bf := JapaneseUiTheme.get_ui_bold_font()
	if bf != null:
		b.add_theme_font_override("font", bf)
	b.add_theme_font_size_override("font_size", maxi(font_sz, 12))
	return b


func _make_cost_pills_row(
	meta: Dictionary,
	override_text: String = "",
	override_col: Color = COL_MUTED,
	include_pop: bool = false,
	compact: bool = false
) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 4 if compact else 6)
	row.add_theme_constant_override("v_separation", 1 if compact else 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if not override_text.is_empty():
		var lbl := Label.new()
		lbl.text = override_text
		JapaneseUiTheme.style_ui_bold_label(lbl, 10 if compact else 12, override_col)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)
		return row

	var specs := [
		{ "k": "wood",  "col": COL_RES_WOOD,  "txt": Color(0.90, 0.72, 0.50), "glyph": "ic_wood.png" },
		{ "k": "food",  "col": COL_RES_FOOD,  "txt": Color(0.95, 0.96, 0.88), "glyph": "ic_food.png" },
		{ "k": "gold",  "col": COL_RES_GOLD,  "txt": Color(1.00, 0.88, 0.36), "glyph": "ic_gold.png" },
		{ "k": "stone", "col": COL_RES_STONE, "txt": Color(0.82, 0.89, 0.96), "glyph": "ic_stone.png" },
	]

	var ic_sz: float = 12.0 if compact else 14.0
	var num_sz: int = 11 if compact else 12
	var any_cost: bool = false
	for sp in specs:
		var amt: int = int(meta.get(sp["k"], 0))
		if amt <= 0:
			continue
		any_cost = true
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2 if compact else 3)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var gtex := _load_ui_glyph(str(sp["glyph"]))
		if gtex != null:
			var ic := TextureRect.new()
			ic.texture = gtex
			ic.custom_minimum_size = Vector2(ic_sz, ic_sz)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.add_child(ic)
		else:
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(7.0, 7.0)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var dst := StyleBoxFlat.new()
			dst.bg_color = sp["col"] as Color
			dst.set_corner_radius_all(4)
			dot.add_theme_stylebox_override("panel", dst)
			chip.add_child(dot)

		var num := Label.new()
		num.text = str(amt)
		JapaneseUiTheme.style_ui_bold_label(num, num_sz, sp["txt"] as Color)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(num)
		row.add_child(chip)

	if include_pop:
		var pop_c: int = int(meta.get("pop_cost", 0))
		if pop_c > 0:
			var plbl := Label.new()
			plbl.text = "· %d" % pop_c
			plbl.add_theme_font_size_override("font_size", 10 if compact else 11)
			plbl.add_theme_color_override("font_color", COL_MUTED)
			plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(plbl)

	if not any_cost:
		var flbl := Label.new()
		flbl.text = "Без затрат"
		flbl.add_theme_font_size_override("font_size", 10 if compact else 12)
		flbl.add_theme_color_override("font_color", COL_MUTED)
		flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(flbl)

	return row


func _make_cmd_tile(
	title: String,
	subtitle: String,
	icon_path: String,
	min_sz: Vector2 = Vector2(150, 70),
	accent: Color = COL_LACQUER_CARD,
	disabled: bool = false,
	active: bool = false,
	sub_color: Color = COL_MUTED,
	cost_meta: Dictionary = {},
	include_pop: bool = false,
	hotkey_tag: String = ""
) -> Button:
	var is_compact: bool = (min_sz.y <= 54.0)
	var b := Button.new()
	b.custom_minimum_size = Vector2(min_sz.x, maxf(min_sz.y, 46.0))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	b.disabled = disabled
	_apply_button_styles(b, accent, COL_GOLD_LINE if active else COL_GOLD_SOFT, 6 if is_compact else 7, 1, 5 if is_compact else 7, 3 if is_compact else 5, active)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 5 if is_compact else 7
	hb.offset_right = -5 if is_compact else -7
	hb.offset_top = 4 if is_compact else 5
	hb.offset_bottom = -4 if is_compact else -5
	hb.add_theme_constant_override("separation", 6 if is_compact else 9)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)

	if not icon_path.is_empty():
		var bsz: float = 42.0 if is_compact else (56.0 if b.custom_minimum_size.y >= 64.0 else 48.0)
		var isz: float = bsz - 3.0 if is_compact else bsz - 4.0
		var badge := _make_ink_icon_badge(icon_path, bsz, isz, COL_GOLD_LINE if active else COL_GOLD_SOFT, false, disabled)
		hb.add_child(badge["frame"])

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.add_theme_constant_override("separation", 1 if is_compact else 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_compact:
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		t_lbl.clip_text = true
		t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t_lbl.clip_text = false
		t_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var title_font_sz: int = 12 if (is_compact or title.length() >= 18) else 14
	if not is_compact and title.length() >= 18:
		b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, 76.0)
		vb.add_theme_constant_override("separation", 1)
	JapaneseUiTheme.style_ui_bold_label(
		t_lbl, title_font_sz,
		Color(0.60, 0.56, 0.50, 0.78) if disabled else (COL_GOLD_BRIGHT if active else COL_HEADING)
	)
	t_lbl.add_theme_constant_override("line_spacing", -2)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)

	if not cost_meta.is_empty():
		var override_txt: String = subtitle if disabled else ""
		var override_c: Color = Color(0.92, 0.52, 0.44, 0.96) if disabled else sub_color
		vb.add_child(_make_cost_pills_row(cost_meta, override_txt, override_c, include_pop, is_compact))
	elif not subtitle.is_empty():
		var s_lbl := Label.new()
		s_lbl.text = subtitle
		s_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_compact:
			s_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			s_lbl.clip_text = true
			s_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			s_lbl.clip_text = false
			s_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		s_lbl.add_theme_font_size_override("font_size", 11 if is_compact else 12)
		s_lbl.add_theme_constant_override("line_spacing", -1)
		s_lbl.add_theme_color_override("font_color", Color(0.88, 0.48, 0.42, 0.94) if disabled else sub_color)
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(s_lbl)
		b.set_meta("_sub_lbl", s_lbl)

	if not hotkey_tag.is_empty():
		var clean_hk := hotkey_tag.replace("[", "").replace("]", "").strip_edges()
		var hk_lbl := Label.new()
		hk_lbl.text = clean_hk
		hk_lbl.anchor_left = 1.0
		hk_lbl.anchor_right = 1.0
		hk_lbl.anchor_top = 0.0
		hk_lbl.anchor_bottom = 0.0
		hk_lbl.offset_left = -22.0
		hk_lbl.offset_right = -5.0
		hk_lbl.offset_top = 2.0
		hk_lbl.offset_bottom = 16.0
		hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		JapaneseUiTheme.style_ui_bold_label(hk_lbl, 10 if is_compact else 11, Color(0.96, 0.85, 0.50, 0.85))
		hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(hk_lbl)

	return b


func _make_portrait_action_card(
	title: String,
	subtitle: String,
	icon_path: String,
	accent: Color = COL_LACQUER_CARD,
	sub_color: Color = COL_MUTED,
	hotkey_tag: String = "",
	ring_col: Color = COL_GOLD_LINE
) -> Button:
	# Richly filled vertical woodblock portrait card (68x68 icon + bold centered title + short status!)
	var b := Button.new()
	b.custom_minimum_size = Vector2(104.0, 126.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	_apply_button_styles(b, accent, COL_GOLD_LINE, 8, 1, 8, 8, false)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 8
	vb.offset_right = -8
	vb.offset_top = 8
	vb.offset_bottom = -8
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 5)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)

	var badge := _make_ink_icon_badge(icon_path, 68.0, 62.0, ring_col, false, false)
	vb.add_child(badge["frame"])

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.clip_text = false
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	JapaneseUiTheme.style_ui_bold_label(t_lbl, 14, COL_HEADING)
	t_lbl.add_theme_constant_override("line_spacing", -1)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)

	var s_lbl := Label.new()
	s_lbl.text = subtitle
	s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_ui_bold_label(s_lbl, 12, sub_color)
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(s_lbl)
	b.set_meta("_sub_lbl", s_lbl)

	if not hotkey_tag.is_empty():
		var hk_pill := PanelContainer.new()
		hk_pill.anchor_left = 1.0
		hk_pill.anchor_right = 1.0
		hk_pill.anchor_top = 0.0
		hk_pill.anchor_bottom = 0.0
		hk_pill.offset_left = -26.0
		hk_pill.offset_right = -6.0
		hk_pill.offset_top = 6.0
		hk_pill.offset_bottom = 24.0
		hk_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk_pill.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.06, 0.05, 0.08, 0.92), COL_GOLD_LINE, 5, 1, 3, 0))
		b.add_child(hk_pill)

		var hk_lbl := Label.new()
		hk_lbl.text = hotkey_tag
		hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hk_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		JapaneseUiTheme.style_ui_bold_label(hk_lbl, 11, COL_GOLD_BRIGHT)
		hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk_pill.add_child(hk_lbl)

	return b


func _make_progress_bar(fill_col: Color, bg_col: Color = Color(0.05, 0.048, 0.056, 0.96), h: float = 14.0, show_pct: bool = false) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.custom_minimum_size = Vector2(0.0, h)
	pb.show_percentage = show_pct
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.border_color = COL_GOLD_SOFT
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	pb.add_theme_stylebox_override("background", bg)
	var fl := StyleBoxFlat.new()
	fl.bg_color = fill_col
	fl.set_corner_radius_all(2)
	pb.add_theme_stylebox_override("fill", fl)
	return pb


func _make_hairline_v(col: Color = COL_GOLD_SOFT) -> ColorRect:
	var cr := ColorRect.new()
	cr.custom_minimum_size = Vector2(1.0, 0.0)
	cr.color = col
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cr


func _make_hairline_h(col: Color = COL_GOLD_SOFT) -> ColorRect:
	var cr := ColorRect.new()
	cr.custom_minimum_size = Vector2(0.0, 1.0)
	cr.color = col
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cr


# =============================================================================
# 2. Hand-Painted Sumi-Wash Top Resource Ribbon (36px Transparent Watercolor Icons)
# =============================================================================

func _build_top_resource_pill_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "TopResourcePillBar"
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 12.0
	bar.offset_right = -12.0
	bar.offset_top = 4.0
	bar.offset_bottom = 62.0
	bar.clip_contents = true
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var top_ribbon_sb := JapaneseUiTheme.make_sumi_top_ribbon(22, 5, Color(1.0, 1.0, 1.0, 0.96))
	if top_ribbon_sb != null:
		top_ribbon_sb.content_margin_top = 5.0
		top_ribbon_sb.content_margin_bottom = 11.0
	bar.add_theme_stylebox_override("panel", top_ribbon_sb)
	_root.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bar.add_child(hbox)

	_lbl_wood = _add_res_chip(hbox, "wood", "Дерево", "Дерево и бамбук", Color(0.95, 0.80, 0.58))
	_lbl_food = _add_res_chip(hbox, "rice", "Рис", "Рис и продовольствие", Color(1.00, 0.88, 0.54))
	_lbl_gold = _add_res_chip(hbox, "gold", "Золото", "Золото Кобан", Color(1.00, 0.90, 0.38))
	_lbl_stone = _add_res_chip(hbox, "stone", "Камень", "Камень Исигаки", Color(0.86, 0.91, 0.97))
	_lbl_pop = _add_res_chip(hbox, "pop", "Люди", "Население и лимит", COL_HEADING)

	# Compact Crimson-Accent Demon Cap Indicator (shown when demons > 0, Demon Barracks built, or Oni >= 100)
	_demon_cap_pill = PanelContainer.new()
	_demon_cap_pill.name = "TopDemonCapPill"
	_demon_cap_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_demon_cap_pill.clip_contents = true
	_demon_cap_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_demon_cap_pill.visible = false
	_demon_cap_pill_sb = _make_lacquer_style(Color(0.165, 0.052, 0.068, 0.94), Color(0.86, 0.28, 0.24, 0.86), 8, 1, 8, 3)
	_demon_cap_pill.add_theme_stylebox_override("panel", _demon_cap_pill_sb)
	_bind_smart_tooltip(_demon_cap_pill, {
		"title": "Лимит армии демонов Они",
		"kanji": "鬼",
		"icon": "ic_fire.png",
		"body": "Базовый лимит армии демонов — 15 на клан (по 5 каждого вида).\nПри Карме Они 500 лимит армии демонов повышается 15→20: +2 к лимиту каждого вида (5 → 7), если карма Они выше 500, а также даются +350 Золота и 3 элитных демона у усадьбы (Дзёрогумо, Ондэко и Суииба), запас кармы копится до 600.\nЕсли Карма Они опустится ниже 500 — лимит вернётся к 15 (новейшие демоны сверх 15 погибнут), а дарованные бонусные демоны перейдут на сторону врага!",
	})
	hbox.add_child(_demon_cap_pill)

	var d_row := HBoxContainer.new()
	d_row.add_theme_constant_override("separation", 6)
	d_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demon_cap_pill.add_child(d_row)

	var d_ic := _make_icon_rect("icons/yokai_oni.png", Vector2(20.0, 20.0))
	d_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d_row.add_child(d_ic)

	var d_tv := VBoxContainer.new()
	d_tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d_tv.add_theme_constant_override("separation", -1)
	d_tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d_row.add_child(d_tv)

	_lbl_demon_cap = Label.new()
	_lbl_demon_cap.text = "0/15"
	_lbl_demon_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_lbl_demon_cap, 15, Color(0.98, 0.68, 0.62), true)
	d_tv.add_child(_lbl_demon_cap)

	var d_cap_lbl := Label.new()
	d_cap_lbl.text = "Демоны"
	d_cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(d_cap_lbl, 10, Color(0.90, 0.56, 0.52, 0.94), false)
	d_tv.add_child(d_cap_lbl)

	_lbl_spirit = _add_res_chip(hbox, "spirit", "Дух", "Дух Ками для Небесной Кисти", COL_SPIRIT)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Top-Bar Sacred Torii Counter & 180s Ascension Countdown Pill (clickable to focus Torii!)
	_torii_pill_btn = Button.new()
	_torii_pill_btn.name = "TopSacredToriiPill"
	_torii_pill_btn.custom_minimum_size = Vector2(118.0, 34.0)
	_torii_pill_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_torii_pill_btn.clip_contents = true
	_torii_pill_btn.tooltip_text = "Священные Тории (клик — перейти к святилищу)\nКаждый захваченный Тории приносит +1.5 Золота/с и +0.35 Духа/с.\nУдержите все 5 Тории 3:00 для победы «Божественное Вознесение»!"
	_apply_button_styles(_torii_pill_btn, Color(0.11, 0.082, 0.11, 0.94), COL_GOLD_LINE, 8, 1, 10, 3, false)
	_torii_pill_btn.pressed.connect(_on_torii_pill_pressed)
	hbox.add_child(_torii_pill_btn)

	var torii_row := HBoxContainer.new()
	torii_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	torii_row.offset_left = 10.0
	torii_row.offset_right = -10.0
	torii_row.alignment = BoxContainer.ALIGNMENT_CENTER
	torii_row.add_theme_constant_override("separation", 6)
	torii_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_torii_pill_btn.add_child(torii_row)

	_torii_icon_ctrl = _ToriiIconControl.new()
	_torii_icon_ctrl.custom_minimum_size = Vector2(18.0, 18.0)
	_torii_icon_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_torii_icon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	torii_row.add_child(_torii_icon_ctrl)

	_torii_lbl = Label.new()
	_torii_lbl.text = "Тории 0/3"
	_torii_lbl.set_meta("_loc_dynamic", true)
	_torii_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_torii_lbl, 13, COL_HEADING)
	torii_row.add_child(_torii_lbl)

	# Compact Live Multiplayer Ping Pill (visible ONLY in multiplayer matches)
	_net_ping_pill = PanelContainer.new()
	_net_ping_pill.name = "MultiplayerPingPill"
	_net_ping_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_net_ping_pill.clip_contents = true
	_net_ping_pill.visible = _is_net_in_game()
	_net_ping_pill.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER_DEEP, COL_GOLD_LINE, 8, 1, 9, 3))
	hbox.add_child(_net_ping_pill)

	_net_ping_lbl = Label.new()
	_net_ping_lbl.text = "● Render · 0 ms"
	_net_ping_lbl.set_meta("_loc_dynamic", true)
	JapaneseUiTheme.style_ui_bold_label(_net_ping_lbl, 12, Color(0.30, 0.90, 0.56))
	_net_ping_pill.add_child(_net_ping_lbl)

	# Era Medallion Pill
	var age_pill := PanelContainer.new()
	age_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	age_pill.clip_contents = true
	age_pill.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.08, 0.068, 0.092, 0.90), COL_GOLD_LINE, 8, 1, 9, 3))
	hbox.add_child(age_pill)

	var era_box := HBoxContainer.new()
	era_box.add_theme_constant_override("separation", 7)
	age_pill.add_child(era_box)

	var era_badge := _make_ink_icon_badge("icons/age_feudal.png", 28.0, 22.0, COL_GOLD_LINE, true)
	_era_icon = era_badge["icon"] as TextureRect
	era_box.add_child(era_badge["frame"])

	_lbl_era = Label.new()
	_lbl_era.text = "I · 弥生 Яёй"
	_lbl_era.set_meta("_loc_dynamic", true)
	JapaneseUiTheme.style_display_label(_lbl_era, 14, COL_GOLD_BRIGHT, false)
	era_box.add_child(_lbl_era)

	hbox.add_child(_make_hairline_v(COL_GOLD_SOFT))

	_lbl_timer = Label.new()
	_lbl_timer.text = "00:00"
	_lbl_timer.set_meta("_loc_dynamic", true)
	_lbl_timer.custom_minimum_size = Vector2(52.0, 0.0)
	_lbl_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_lbl_timer, 15, COL_HEADING, true)
	hbox.add_child(_lbl_timer)

	_btn_pause = _make_compact_btn("Пауза", "", Vector2(66, 32), COL_LACQUER_CARD, 13, false, false)
	_btn_pause.set_meta("_loc_dynamic", true)
	_btn_pause.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_pause.tooltip_text = "Пауза / Продолжить"
	_btn_pause.pressed.connect(_toggle_sim_pause)
	hbox.add_child(_btn_pause)

	_btn_speed = _make_compact_btn("1.0x", "", Vector2(52, 32), COL_LACQUER_CARD, 13, false, false)
	_btn_speed.set_meta("_loc_dynamic", true)
	_btn_speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_speed.tooltip_text = "Скорость игры"
	_btn_speed.pressed.connect(_cycle_speed)
	hbox.add_child(_btn_speed)

	_btn_time = _make_compact_btn("День", "", Vector2(72, 32), COL_LACQUER_CARD, 13, false, false)
	_btn_time.set_meta("_loc_dynamic", true)
	_btn_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_time.tooltip_text = "Сменить время суток [T]"
	_btn_time.visible = (world != null and world.can_manual_cycle_time_of_day())
	_btn_time.pressed.connect(func() -> void:
		world.cycle_time_of_day()
		_play_click()
	)
	hbox.add_child(_btn_time)

	# Clean vermilion Menu button (NO FPS button clutter, NO [Esc] bracket clutter!)
	var pause_btn := _make_compact_btn("Меню", "", Vector2(88, 34), COL_VERMILION_BG, 14, false, false)
	pause_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	JapaneseUiTheme.apply_hanko_button(pause_btn, 14, 4, Color.WHITE, true)
	pause_btn.tooltip_text = "Пауза и настройки [Esc]"
	pause_btn.pressed.connect(toggle_pause_modal)
	hbox.add_child(pause_btn)

	# Non-interactive Multiplayer Pause Banner below top bar
	_mp_pause_banner = PanelContainer.new()
	_mp_pause_banner.name = "MultiplayerPauseBanner"
	_mp_pause_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mp_pause_banner.offset_left = -220.0
	_mp_pause_banner.offset_right = 220.0
	_mp_pause_banner.offset_top = 68.0
	_mp_pause_banner.offset_bottom = 104.0
	_mp_pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mp_pause_banner.visible = false
	_mp_pause_banner.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER_DEEP, COL_GOLD_BRIGHT, 8, 2, 16, 6))
	_root.add_child(_mp_pause_banner)

	_mp_pause_lbl = Label.new()
	_mp_pause_lbl.text = "ПАУЗА · Хост приостановил матч"
	_mp_pause_lbl.set_meta("_loc_dynamic", true)
	_mp_pause_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_pause_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mp_pause_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_mp_pause_lbl, 14, COL_GOLD_BRIGHT, true)
	_mp_pause_banner.add_child(_mp_pause_lbl)


func _add_res_chip(parent: Control, res_key: String, label_ru: String, tooltip: String, val_col: Color) -> Label:
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_STOP
	hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_theme_constant_override("separation", 7)
	var tip_icon: String = ""
	var tip_body: String = tooltip
	match res_key:
		"wood":
			tip_icon = "ic_wood.png"
			tip_body = "Дерево и бамбук для возведения построек, луков и осадных орудий. Добывается крестьянами из лесов."
		"rice":
			tip_icon = "ic_food.png"
			tip_body = "Рис и продовольствие для найма крестьян, воинов и перехода в новые эпохи. Добывается на фермах, ягодах и охоте."
		"gold":
			tip_icon = "ic_gold.png"
			tip_body = "Золото Кобан для элитных самураев, технологий, героев и торговли на рынке."
		"stone":
			tip_icon = "ic_stone.png"
			tip_body = "Камень Исигаки для замков, дозорных башен, крепостных стен и укреплений."
		"pop":
			tip_icon = "ic_hp.png"
			tip_body = "Текущая численность и лимит населения клана. Стройте дома и усадьбы, чтобы расширить лимит."
		"spirit":
			tip_icon = "ic_spirit.png"
			tip_body = "Дух Ками питает Небесную Кисть Аматэрасу. Пополняется со временем, от святилищ и Священных Тории."
	_bind_smart_tooltip(hb, {
		"title": label_ru,
		"icon": tip_icon,
		"body": tip_body,
	})

	# Crisp 34x34 hand-painted transparent Ukiyo-e icon sitting comfortably inside dark sumi ribbon!
	var tr := TextureRect.new()
	tr.texture = JapaneseUiTheme.load_resource_icon(res_key)
	tr.custom_minimum_size = Vector2(34.0, 34.0)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tr)

	var tv := VBoxContainer.new()
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.add_theme_constant_override("separation", -1)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tv)

	var lbl := Label.new()
	lbl.text = "0"
	JapaneseUiTheme.style_ui_bold_label(lbl, 19, val_col, true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(lbl)

	var cap := Label.new()
	cap.text = label_ru
	JapaneseUiTheme.style_ui_bold_label(cap, 11, Color(0.84, 0.80, 0.72, 0.94), false)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(cap)

	parent.add_child(hb)
	return lbl


# =============================================================================
# 3. Interactive Left Kitsune <-> Oni Karma Card (with 100/200/300/400 ticks!)
# =============================================================================

func _build_left_karma_card() -> void:
	var card := PanelContainer.new()
	_karma_card_panel = card
	card.name = "KarmaInteractiveCard"
	card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	card.offset_left = 12
	card.offset_right = 136
	card.offset_top = -182
	card.offset_bottom = 178
	card.clip_contents = true
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(12, 12, Color(1.0, 1.0, 1.0, 0.95)))
	_root.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	# Dual warm woodblock circular emblems
	var icons_row := HBoxContainer.new()
	icons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	icons_row.add_theme_constant_override("separation", 12)
	icons_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k_emblem := _make_ink_icon_badge("icons/yokai_kitsune.png", 38.0, 32.0, COL_KITSUNE, true)
	var o_emblem := _make_ink_icon_badge("icons/yokai_oni.png", 38.0, 32.0, COL_ONI, true)
	icons_row.add_child(k_emblem["frame"])
	icons_row.add_child(o_emblem["frame"])
	vb.add_child(icons_row)

	# Dual vertical progress tracks + center 400/300/200/100 tick labels
	var bars_row := HBoxContainer.new()
	bars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bars_row.add_theme_constant_override("separation", 6)
	bars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bars_row)

	var track_h: float = 152.0
	_karma_k_fill_mini = _build_vertical_karma_track(bars_row, 16.0, track_h, COL_KITSUNE, Color(0.92, 0.74, 0.30, 0.65))

	var scale_col := Control.new()
	scale_col.custom_minimum_size = Vector2(30.0, track_h)
	scale_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_row.add_child(scale_col)

	var tick_specs := [
		{ "val": "500", "frac": 0.05, "col": COL_GOLD_BRIGHT },
		{ "val": "400", "frac": 0.23, "col": COL_IVORY },
		{ "val": "300", "frac": 0.42, "col": COL_IVORY },
		{ "val": "200", "frac": 0.61, "col": COL_IVORY },
		{ "val": "100", "frac": 0.80, "col": COL_IVORY },
	]
	for ts in tick_specs:
		var tlbl := Label.new()
		tlbl.text = str(ts["val"])
		tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tlbl.anchor_left = 0.0
		tlbl.anchor_right = 1.0
		tlbl.anchor_top = float(ts["frac"])
		tlbl.anchor_bottom = float(ts["frac"])
		tlbl.offset_top = -8.0
		tlbl.offset_bottom = 8.0
		JapaneseUiTheme.style_ui_bold_label(tlbl, 11, ts["col"] as Color)
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scale_col.add_child(tlbl)

	_karma_o_fill_mini = _build_vertical_karma_track(bars_row, 16.0, track_h, COL_ONI, Color(0.86, 0.24, 0.24, 0.65))

	# Crisp live numeric scores row
	var scores_row := HBoxContainer.new()
	scores_row.alignment = BoxContainer.ALIGNMENT_CENTER
	scores_row.add_theme_constant_override("separation", 14)
	scores_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(scores_row)

	_karma_k_lbl_mini = Label.new()
	_karma_k_lbl_mini.text = "0"
	_karma_k_lbl_mini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_karma_k_lbl_mini.custom_minimum_size = Vector2(34, 0)
	JapaneseUiTheme.style_ui_bold_label(_karma_k_lbl_mini, 14, COL_KITSUNE)
	_karma_k_lbl_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scores_row.add_child(_karma_k_lbl_mini)

	_karma_o_lbl_mini = Label.new()
	_karma_o_lbl_mini.text = "0"
	_karma_o_lbl_mini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_karma_o_lbl_mini.custom_minimum_size = Vector2(34, 0)
	JapaneseUiTheme.style_ui_bold_label(_karma_o_lbl_mini, 14, COL_ONI)
	_karma_o_lbl_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scores_row.add_child(_karma_o_lbl_mini)

	_karma_tier_lbl = Label.new()
	_karma_tier_lbl.text = "Баланс"
	_karma_tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_karma_tier_lbl.clip_text = true
	_karma_tier_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	JapaneseUiTheme.style_ui_bold_label(_karma_tier_lbl, 12, COL_IVORY)
	_karma_tier_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_karma_tier_lbl)

	var cap_box := PanelContainer.new()
	cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_box.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.18, 0.14, 0.07, 0.94), COL_GOLD_LINE, 5, 1, 8, 3))
	vb.add_child(cap_box)

	var cap_lbl := Label.new()
	cap_lbl.text = "Свиток · K"
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(cap_lbl, 12, COL_GOLD_BRIGHT)
	cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_box.add_child(cap_lbl)

	var hit := Button.new()
	hit.name = "KarmaCardHitButton"
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.focus_mode = Control.FOCUS_NONE
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hit.tooltip_text = "Открыть Свиток Кармы [K]"

	var n_st := StyleBoxFlat.new()
	n_st.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	n_st.set_corner_radius_all(8)
	hit.add_theme_stylebox_override("normal", n_st)

	var h_st := StyleBoxFlat.new()
	h_st.bg_color = Color(0.97, 0.84, 0.44, 0.09)
	h_st.border_color = COL_GOLD_BRIGHT
	h_st.set_border_width_all(2)
	h_st.set_corner_radius_all(8)
	hit.add_theme_stylebox_override("hover", h_st)

	var p_st := StyleBoxFlat.new()
	p_st.bg_color = Color(0.97, 0.84, 0.44, 0.16)
	p_st.border_color = COL_GOLD_BRIGHT
	p_st.set_border_width_all(2)
	p_st.set_corner_radius_all(8)
	hit.add_theme_stylebox_override("pressed", p_st)
	hit.add_theme_stylebox_override("focus", h_st)

	hit.pressed.connect(func() -> void:
		toggle_karma_modal()
		_play_click()
	)
	card.add_child(hit)


func _build_vertical_karma_track(parent: Control, w: float, h: float, fill_col: Color, border_col: Color) -> ColorRect:
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(w, h)
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fst := StyleBoxFlat.new()
	fst.bg_color = COL_LACQUER_DEEP
	fst.border_color = border_col
	fst.set_border_width_all(1)
	fst.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", fst)
	parent.add_child(frame)

	var fill := ColorRect.new()
	fill.color = fill_col
	fill.anchor_left = 0.0
	fill.anchor_right = 1.0
	fill.anchor_bottom = 1.0
	fill.anchor_top = 1.0
	fill.offset_left = 2.0
	fill.offset_right = -2.0
	fill.offset_top = 0.0
	fill.offset_bottom = -2.0
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(fill)

	# Crisp milestone tick notches at 400 (0.2), 300 (0.4), 200 (0.6), 100 (0.8)
	for t in [0.2, 0.4, 0.6, 0.8]:
		var tick := ColorRect.new()
		tick.color = Color(0.97, 0.93, 0.82, 0.36)
		tick.anchor_left = 0.0
		tick.anchor_right = 1.0
		tick.anchor_top = t
		tick.anchor_bottom = t
		tick.offset_top = 0.0
		tick.offset_bottom = 1.0
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(tick)

	return fill


# =============================================================================
# 4. Resizable Bottom HUD Shell: Drag Handle + Minimap | Jiku Scroll Dock | Enso Brush
# =============================================================================

func _build_bottom_resizable_shell() -> void:
	_bottom_shell = VBoxContainer.new()
	_bottom_shell.name = "ResizableBottomHudShell"
	_bottom_shell.anchor_left = 0.0
	_bottom_shell.anchor_right = 1.0
	_bottom_shell.anchor_top = 1.0
	_bottom_shell.anchor_bottom = 1.0
	_bottom_shell.offset_left = 12.0
	_bottom_shell.offset_right = -12.0
	_bottom_shell.offset_top = -(10.0 + _hud_bottom_height + 24.0)
	_bottom_shell.offset_bottom = -10.0
	_bottom_shell.add_theme_constant_override("separation", 3)
	_bottom_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bottom_shell)

	# --- Tactile Burnished-Gold Drag Resize Bar (▲ ═══ ▼ + − / + quick buttons) ---
	_resize_bar_row = HBoxContainer.new()
	_resize_bar_row.name = "BottomHudResizeHandleRow"
	_resize_bar_row.custom_minimum_size = Vector2(0.0, 21.0)
	_resize_bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_resize_bar_row.add_theme_constant_override("separation", 6)
	_resize_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_shell.add_child(_resize_bar_row)

	var shrink_btn := _make_compact_btn("−", "", Vector2(28, 21), Color(0.11, 0.095, 0.13, 0.94), 13, false, false)
	shrink_btn.tooltip_text = "Сжать нижнюю панель"
	shrink_btn.pressed.connect(func() -> void:
		_set_hud_bottom_height(_hud_bottom_height - 24.0, true)
		_play_click()
	)
	_resize_bar_row.add_child(shrink_btn)

	var grip := PanelContainer.new()
	grip.name = "HudHeightDragGrip"
	grip.custom_minimum_size = Vector2(188.0, 21.0)
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	grip.tooltip_text = "Потяните вверх или вниз, чтобы изменить размер панели"
	var grip_idle := _make_lacquer_style(Color(0.095, 0.082, 0.112, 0.94), COL_GOLD_LINE, 8, 1, 14, 1)
	var grip_hot := _make_lacquer_style(Color(0.22, 0.17, 0.09, 0.98), COL_GOLD_BRIGHT, 8, 2, 14, 1)
	grip.add_theme_stylebox_override("panel", grip_idle)
	grip.mouse_entered.connect(func() -> void: grip.add_theme_stylebox_override("panel", grip_hot))
	grip.mouse_exited.connect(func() -> void:
		if not _hud_resizing:
			grip.add_theme_stylebox_override("panel", grip_idle)
	)
	grip.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_hud_resizing = true
					_hud_resize_start_y = mb.global_position.y
					_hud_resize_start_h = _hud_bottom_height
					grip.add_theme_stylebox_override("panel", grip_hot)
					_resize_grip_lbl.text = "▲  %d пикс.  ▼" % int(round(_hud_bottom_height))
				else:
					_hud_resizing = false
					grip.add_theme_stylebox_override("panel", grip_idle)
					_resize_grip_lbl.text = "▲   ═══   ▼"
				grip.accept_event()
		elif ev is InputEventMouseMotion and _hud_resizing:
			var mm := ev as InputEventMouseMotion
			var dy: float = _hud_resize_start_y - mm.global_position.y
			_set_hud_bottom_height(_hud_resize_start_h + dy, true)
			_resize_grip_lbl.text = "▲  %d пикс.  ▼" % int(round(_hud_bottom_height))
			grip.accept_event()
	)
	_resize_bar_row.add_child(grip)

	_resize_grip_lbl = Label.new()
	_resize_grip_lbl.text = "▲   ═══   ▼"
	_resize_grip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resize_grip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_resize_grip_lbl, 11, COL_GOLD_BRIGHT)
	_resize_grip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grip.add_child(_resize_grip_lbl)

	var expand_btn := _make_compact_btn("+", "", Vector2(28, 21), Color(0.11, 0.095, 0.13, 0.94), 13, false, false)
	expand_btn.tooltip_text = "Растянуть нижнюю панель"
	expand_btn.pressed.connect(func() -> void:
		_set_hud_bottom_height(_hud_bottom_height + 24.0, true)
		_play_click()
	)
	_resize_bar_row.add_child(expand_btn)

	# --- Bottom 3-Column Row: Minimap | Center Jiku Scroll Dock | Celestial Brush Inkwell ---
	var row := HBoxContainer.new()
	row.name = "BottomHudColumns"
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_shell.add_child(row)

	# 1. Left Wing: Ornate Square Minimap Scroll
	_minimap_frame = PanelContainer.new()
	_minimap_frame.name = "BottomLeftMinimap"
	_minimap_frame.custom_minimum_size = Vector2(_hud_bottom_height, _hud_bottom_height)
	_minimap_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_minimap_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap_frame.add_theme_stylebox_override("panel", JapaneseUiTheme.make_minimap_frame(10))
	row.add_child(_minimap_frame)

	_minimap = MinimapView.new()
	_minimap.setup(world, cam_input)
	_minimap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_minimap_frame.add_child(_minimap)

	_minimap_ping_overlay = _MinimapPingOverlay.new()
	_minimap_ping_overlay.name = "MinimapTacticalPingOverlay"
	_minimap_ping_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_minimap_ping_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_ping_overlay.clip_contents = true
	_minimap_ping_overlay.z_index = 10
	_minimap_ping_overlay.world = world
	_minimap.add_child(_minimap_ping_overlay)

	# 2. Center Stage: Ornate Sumi-and-Gold Command Scroll flanked by Carved Cedar Jiku Rollers!
	_center_scroll_wrap = HBoxContainer.new()
	_center_scroll_wrap.name = "CenterCommandScrollWrap"
	_center_scroll_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center_scroll_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_scroll_wrap.add_theme_constant_override("separation", -4)
	row.add_child(_center_scroll_wrap)

	_center_scroll_wrap.add_child(JapaneseUiTheme.make_jiku_roller(18.0))

	_center_dock = PanelContainer.new()
	_center_dock.name = "BottomCenterCommandDock"
	_center_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_dock.clip_contents = true
	_center_dock.mouse_filter = Control.MOUSE_FILTER_STOP
	_center_dock.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(14, 10, Color(1.0, 1.0, 1.0, 0.97)))
	_center_scroll_wrap.add_child(_center_dock)

	_center_scroll_wrap.add_child(JapaneseUiTheme.make_jiku_roller(18.0))

	_populate_center_command_dock()

	# 3. Right Wing: Celestial Brush Inkwell with 3 Circular Enso Medallions
	_build_bottom_brush_inkwell(row)


func _populate_center_command_dock() -> void:
	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 12)
	_center_dock.add_child(main_row)

	# --- Left Sub-Pane: Woodblock Portrait, Full Wrapped Title/Role, Vitals, Stats & Readable Lore ---
	_sel_pane = VBoxContainer.new()
	_sel_pane.name = "SelectionInfoPane"
	_sel_pane.custom_minimum_size = Vector2(304.0, 0.0)
	_sel_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sel_pane.clip_contents = true
	_sel_pane.add_theme_constant_override("separation", 5)
	main_row.add_child(_sel_pane)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 10)
	_sel_pane.add_child(head_row)

	var p_badge := _make_ink_icon_badge("icons/civ_oda.png", 64.0, 56.0, COL_GOLD_LINE, false, false)
	_sel_portrait_frame = p_badge["frame"] as PanelContainer
	_sel_portrait = p_badge["icon"] as TextureRect
	head_row.add_child(_sel_portrait_frame)

	# Clickable Clan Mon overlay ring (active ONLY when idle -> toggles Clan Scroll Dossier Popup!)
	_sel_portrait_btn = Button.new()
	_sel_portrait_btn.name = "ClanCrestToggleBtn"
	_sel_portrait_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sel_portrait_btn.focus_mode = Control.FOCUS_NONE
	_sel_portrait_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_sel_portrait_btn.visible = false
	var cp_n := StyleBoxFlat.new()
	cp_n.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	cp_n.set_corner_radius_all(6)
	var cp_h := StyleBoxFlat.new()
	cp_h.bg_color = Color(0.97, 0.84, 0.44, 0.14)
	cp_h.border_color = COL_GOLD_BRIGHT
	cp_h.set_border_width_all(2)
	cp_h.set_corner_radius_all(6)
	var cp_p := StyleBoxFlat.new()
	cp_p.bg_color = Color(0.97, 0.84, 0.44, 0.24)
	cp_p.border_color = COL_GOLD_BRIGHT
	cp_p.set_border_width_all(2)
	cp_p.set_corner_radius_all(6)
	_sel_portrait_btn.add_theme_stylebox_override("normal", cp_n)
	_sel_portrait_btn.add_theme_stylebox_override("hover", cp_h)
	_sel_portrait_btn.add_theme_stylebox_override("pressed", cp_p)
	_sel_portrait_btn.add_theme_stylebox_override("focus", cp_h)
	_bind_smart_tooltip(_sel_portrait_btn, {
		"title": "Свиток клана",
		"kanji": "家紋",
		"icon": "ic_scroll.png",
		"body": "Нажмите, чтобы открыть описание, бонусы и уникального воина вашего клана.",
	})
	_sel_portrait_btn.pressed.connect(func() -> void:
		_toggle_clan_scroll_popup()
		_play_click()
	)
	_sel_portrait_frame.add_child(_sel_portrait_btn)

	var head_v := VBoxContainer.new()
	head_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_v.add_theme_constant_override("separation", 2)
	head_row.add_child(head_v)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	head_v.add_child(name_row)

	_sel_name_lbl = Label.new()
	_sel_name_lbl.text = "Клан Сэнгоку"
	_sel_name_lbl.set_meta("_loc_dynamic", true)
	_sel_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_name_lbl.clip_text = false
	_sel_name_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	JapaneseUiTheme.style_display_label(_sel_name_lbl, 16, COL_GOLD_BRIGHT, false)
	_sel_name_lbl.add_theme_constant_override("line_spacing", -1)
	name_row.add_child(_sel_name_lbl)

	_clan_scroll_btn = Button.new()
	_clan_scroll_btn.name = "ClanScrollDossierBtn"
	_clan_scroll_btn.text = "Свиток"
	_clan_scroll_btn.custom_minimum_size = Vector2(72.0, 22.0)
	_clan_scroll_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clan_scroll_btn.visible = false
	var sc_tex := _load_ui_glyph("ic_scroll.png")
	if sc_tex != null:
		_clan_scroll_btn.icon = sc_tex
		_clan_scroll_btn.expand_icon = true
		_clan_scroll_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_apply_button_styles(_clan_scroll_btn, Color(0.18, 0.14, 0.08, 0.94), COL_GOLD_LINE, 5, 1, 6, 2, false)
	var sc_bf := JapaneseUiTheme.get_ui_bold_font()
	if sc_bf != null:
		_clan_scroll_btn.add_theme_font_override("font", sc_bf)
	_clan_scroll_btn.add_theme_font_size_override("font_size", 11)
	_clan_scroll_btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_bind_smart_tooltip(_clan_scroll_btn, {
		"title": "Свиток клана",
		"kanji": "家紋",
		"icon": "ic_scroll.png",
		"body": "Нажмите, чтобы открыть описание, бонусы и уникального воина клана.",
	})
	_clan_scroll_btn.pressed.connect(func() -> void:
		_toggle_clan_scroll_popup()
		_play_click()
	)
	name_row.add_child(_clan_scroll_btn)

	_sel_role_lbl = Label.new()
	_sel_role_lbl.text = "Ками но Куни"
	_sel_role_lbl.set_meta("_loc_dynamic", true)
	_sel_role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_role_lbl.clip_text = false
	_sel_role_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_sel_role_lbl.add_theme_font_size_override("font_size", 13)
	_sel_role_lbl.add_theme_constant_override("line_spacing", -1)
	_sel_role_lbl.add_theme_color_override("font_color", Color(0.90, 0.82, 0.64))
	head_v.add_child(_sel_role_lbl)

	_sel_hp_wrap = Control.new()
	_sel_hp_wrap.custom_minimum_size = Vector2(0.0, 17.0)
	_sel_hp_wrap.visible = false
	head_v.add_child(_sel_hp_wrap)

	_sel_hp_bar = _make_progress_bar(Color(0.20, 0.72, 0.36, 0.96), COL_LACQUER_DEEP, 17.0, false)
	_sel_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sel_hp_fill_sb = _sel_hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_sel_hp_wrap.add_child(_sel_hp_bar)

	_sel_hp_text = Label.new()
	_sel_hp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sel_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sel_hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_sel_hp_text, 11, Color(0.99, 0.98, 0.94), true)
	_sel_hp_wrap.add_child(_sel_hp_text)

	_sel_mana_wrap = Control.new()
	_sel_mana_wrap.custom_minimum_size = Vector2(0.0, 15.0)
	_sel_mana_wrap.visible = false
	head_v.add_child(_sel_mana_wrap)

	_sel_mana_bar = _make_progress_bar(COL_MANA, COL_LACQUER_DEEP, 15.0, false)
	_sel_mana_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sel_mana_wrap.add_child(_sel_mana_bar)

	_sel_mana_text = Label.new()
	_sel_mana_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sel_mana_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sel_mana_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_sel_mana_text, 10, Color(0.95, 0.98, 1.0), true)
	_sel_mana_wrap.add_child(_sel_mana_text)

	_sel_pills_row = HBoxContainer.new()
	_sel_pills_row.add_theme_constant_override("separation", 4)
	_sel_pills_row.visible = false
	_sel_pane.add_child(_sel_pills_row)

	_sel_queue_box = VBoxContainer.new()
	_sel_queue_box.add_theme_constant_override("separation", 2)
	_sel_queue_box.visible = false
	_sel_pane.add_child(_sel_queue_box)

	_sel_queue_lbl = Label.new()
	_sel_queue_lbl.set_meta("_loc_dynamic", true)
	JapaneseUiTheme.style_ui_bold_label(_sel_queue_lbl, 12, COL_SPIRIT)
	_sel_queue_box.add_child(_sel_queue_lbl)

	_sel_queue_bar = _make_progress_bar(COL_GOLD_BRIGHT, COL_LACQUER_DEEP, 8.0, false)
	_sel_queue_box.add_child(_sel_queue_bar)

	_sel_desc_scroll = ScrollContainer.new()
	_sel_desc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sel_desc_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sel_pane.add_child(_sel_desc_scroll)

	_sel_desc_lbl = Label.new()
	_sel_desc_lbl.set_meta("_loc_dynamic", true)
	_sel_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_desc_lbl.add_theme_font_size_override("font_size", 13)
	_sel_desc_lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.88))
	_sel_desc_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.85))
	_sel_desc_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_sel_desc_lbl.add_theme_constant_override("line_spacing", 1)
	_sel_desc_scroll.add_child(_sel_desc_lbl)

	# High-Utility Idle Clan Quick-Stats & Command Shortcuts (replaces giant lore wall in Case 5!)
	_sel_clan_quick_box = VBoxContainer.new()
	_sel_clan_quick_box.name = "IdleClanQuickStatsBox"
	_sel_clan_quick_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sel_clan_quick_box.add_theme_constant_override("separation", 5)
	_sel_clan_quick_box.visible = false
	_sel_pane.add_child(_sel_clan_quick_box)

	var era_strip := PanelContainer.new()
	era_strip.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.075, 0.068, 0.090, 0.94), COL_GOLD_SOFT, 6, 1, 8, 3))
	_sel_clan_quick_box.add_child(era_strip)

	var era_row := HBoxContainer.new()
	era_row.add_theme_constant_override("separation", 6)
	era_strip.add_child(era_row)

	_clan_era_pill_lbl = Label.new()
	_clan_era_pill_lbl.text = "Эпоха I · Яёй"
	_clan_era_pill_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_ui_bold_label(_clan_era_pill_lbl, 11, COL_GOLD_BRIGHT)
	era_row.add_child(_clan_era_pill_lbl)

	_clan_karma_pill_lbl = Label.new()
	_clan_karma_pill_lbl.text = "Баланс"
	_clan_karma_pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	JapaneseUiTheme.style_ui_bold_label(_clan_karma_pill_lbl, 11, COL_IVORY)
	era_row.add_child(_clan_karma_pill_lbl)

	var qgrid := GridContainer.new()
	qgrid.columns = 2
	qgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qgrid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	qgrid.add_theme_constant_override("h_separation", 5)
	qgrid.add_theme_constant_override("v_separation", 5)
	_sel_clan_quick_box.add_child(qgrid)

	_clan_quick_tc_val = _make_idle_clan_stat_pill(
		qgrid, "Усадьба", "H", "ic_armor.png", COL_GOLD_BRIGHT,
		{ "title": "Главная усадьба", "hotkey": "H", "icon": "ic_armor.png", "body": "Мгновенно перенести камеру к Главной усадьбе и выбрать её для найма крестьян или перехода в эпоху." },
		_macro_jump_to_town_center
	)
	_clan_quick_idle_val = _make_idle_clan_stat_pill(
		qgrid, "Свободны", ".", "ic_speed.png", COL_SPIRIT,
		{ "title": "Свободные крестьяне", "hotkey": ".", "icon": "ic_speed.png", "body": "Найти и выбрать свободного крестьянина без задания, чтобы отправить его на добычу или стройку." },
		_macro_select_idle_villager
	)
	_clan_quick_army_val = _make_idle_clan_stat_pill(
		qgrid, "Воины", ",", "ic_dmg.png", Color(0.98, 0.72, 0.48),
		{ "title": "Армия клана", "hotkey": ",", "icon": "ic_dmg.png", "body": "Выбрать все боевые отряды клана и перенести камеру к центру построения." },
		_macro_select_all_military
	)
	_clan_quick_torii_val = _make_idle_clan_stat_pill(
		qgrid, "Тории", "", "ic_spirit.png", COL_KITSUNE,
		{ "title": "Священные Тории", "kanji": "鳥居", "icon": "ic_spirit.png", "body": "Клик — перейти к следующему Священному Тории. Каждый приносит +1.5 Золота/с и +1.15 Духа/с." },
		_on_torii_pill_pressed
	)

	_sel_multi_box = VBoxContainer.new()
	_sel_multi_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sel_multi_box.add_theme_constant_override("separation", 5)
	_sel_multi_box.visible = false
	_sel_pane.add_child(_sel_multi_box)

	_sel_multi_summary = Label.new()
	_sel_multi_summary.set_meta("_loc_dynamic", true)
	_sel_multi_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_multi_summary.add_theme_font_size_override("font_size", 12)
	_sel_multi_summary.add_theme_color_override("font_color", COL_IVORY)
	_sel_multi_box.add_child(_sel_multi_summary)

	var multi_scroll := ScrollContainer.new()
	multi_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	multi_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sel_multi_box.add_child(multi_scroll)

	_sel_multi_grid = GridContainer.new()
	_sel_multi_grid.columns = 5
	_sel_multi_grid.add_theme_constant_override("h_separation", 5)
	_sel_multi_grid.add_theme_constant_override("v_separation", 5)
	multi_scroll.add_child(_sel_multi_grid)

	main_row.add_child(_make_hairline_v(COL_GOLD_LINE))

	# --- Right Sub-Pane: Scrollable Categorized Command Matrix (scales effortlessly 124..320px!) ---
	var cmd_scroll := ScrollContainer.new()
	cmd_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cmd_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cmd_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	main_row.add_child(cmd_scroll)

	_cmd_host = VBoxContainer.new()
	_cmd_host.name = "CategorizedCommandDeck"
	_cmd_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cmd_host.add_theme_constant_override("separation", 6)
	cmd_scroll.add_child(_cmd_host)


func _build_bottom_brush_inkwell(parent: Control) -> void:
	_brush_card = PanelContainer.new()
	_brush_card.name = "BottomRightCelestialBrush"
	_brush_card.custom_minimum_size = Vector2(258.0, _hud_bottom_height)
	_brush_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_brush_card.clip_contents = true
	_brush_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_brush_card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(12, 10, Color(1.0, 1.0, 1.0, 0.97)))
	parent.add_child(_brush_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_brush_card.add_child(vb)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 6)
	vb.add_child(hrow)

	var title := Label.new()
	title.text = "Кисть Аматэрасу"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(title, 15, COL_GOLD_BRIGHT, false)
	hrow.add_child(title)

	_brush_spirit_lbl = Label.new()
	_brush_spirit_lbl.text = "60/150"
	JapaneseUiTheme.style_ui_bold_label(_brush_spirit_lbl, 14, COL_SPIRIT)
	hrow.add_child(_brush_spirit_lbl)

	_brush_spirit_bar = _make_progress_bar(COL_SPIRIT, COL_LACQUER_DEEP, 8.0, false)
	_brush_spirit_bar.max_value = 150.0
	_brush_spirit_bar.value = 60.0
	vb.add_child(_brush_spirit_bar)

	# 4 Circular Enso Calligraphy Medallions side-by-side (Цветение, Гроза, Вихрь, Рассвет!)
	_brush_medallions_row = HBoxContainer.new()
	_brush_medallions_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_brush_medallions_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_brush_medallions_row.add_theme_constant_override("separation", 4)
	vb.add_child(_brush_medallions_row)

	_brush_btns.clear()
	_brush_status_lbls.clear()
	_brush_ring_controls.clear()
	_brush_icon_frames.clear()
	_brush_ring_rects.clear()
	_brush_sweep_controls.clear()

	var defs := [
		{ "key": "bloom",   "hk": "5", "name": "Цветение Сакуры",   "short": "Цветение", "kanji": "桜花", "cost": 40, "cd": 40, "icon": "icons/brush_bloom.png",   "ring": Color(1.0, 0.478, 0.659, 1.0), "fallback_desc": "Пробуждает лепестки сакуры и мгновенно исцеляет союзников (+150 HP · откат 40с)." },
		{ "key": "thunder", "hk": "6", "name": "Небесная Молния",   "short": "Гроза",    "kanji": "迅雷", "cost": 65, "cd": 35, "icon": "icons/brush_thunder.png", "ring": Color(1.0, 0.839, 0.310, 1.0), "fallback_desc": "Обрушивает небесную грозу на врагов и постройки." },
		{ "key": "gale",    "hk": "7", "name": "Вихрь Ками",        "short": "Вихрь",    "kanji": "疾風", "cost": 50, "cd": 30, "icon": "icons/brush_gale.png",    "ring": Color(0.302, 0.878, 0.800, 1.0), "fallback_desc": "Ускоряет движение и темп атаки союзников потоком ветра." },
		{ "key": "sunrise", "hk": "V", "name": "Рассвет Аматэрасу", "short": "Рассвет",  "kanji": "日輪", "cost": 75, "cd": 40, "icon": "__sunrise_sun_disc__",    "ring": Color(1.0, 0.722, 0.220, 1.0), "fallback_desc": "Рассвет Аматэрасу (日輪): открывает 20м тумана войны на 14с, лечит союзников +35 HP, снимает скрытность синоби и наносит 45 урона демонам." },
	]
	var enso_tex := JapaneseUiTheme.load_ui_tex("brush_medallion_ring.png")

	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var bkey: String = str(d["key"])
		var bcost: int = int(d["cost"])
		var bcd: int = int(d["cd"])
		var bname_full: String = str(d["name"])
		var bkanji: String = str(d["kanji"])
		var bdesc: String = str(d["fallback_desc"])
		for bm in world.brush_meta:
			if str(bm.get("key", "")) == bkey:
				bdesc = str(bm.get("description", bdesc))
				bname_full = str(bm.get("name", bname_full))
				bkanji = str(bm.get("kanji", bkanji))
				bcost = int(bm.get("spirit_cost", bcost))
				bcd = int(bm.get("cooldown", bcd))
				break

		var col_v := VBoxContainer.new()
		col_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col_v.alignment = BoxContainer.ALIGNMENT_CENTER
		col_v.add_theme_constant_override("separation", 3)
		_brush_medallions_row.add_child(col_v)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(58.0, 58.0)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_bind_smart_tooltip(btn, {
			"title": bname_full,
			"kanji": bkanji,
			"hotkey": str(d["hk"]),
			"spirit": bcost,
			"cd": bcd,
			"body": bdesc,
		})
		var empty_sb := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		btn.add_theme_stylebox_override("disabled", empty_sb)
		JapaneseUiTheme.attach_button_juice(btn, 1.08, 0.94)
		col_v.add_child(btn)
		_brush_ring_controls.append(btn)

		# Hand-painted golden Enso inkwell ring
		var ring_rect := TextureRect.new()
		ring_rect.texture = enso_tex
		ring_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		ring_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ring_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ring_rect.modulate = (d["ring"] as Color).lerp(Color.WHITE, 0.45)
		ring_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(ring_rect)
		_brush_ring_rects.append(ring_rect)

		# Warm circular woodblock icon nestled cleanly inside the Enso ring
		var icon_center := CenterContainer.new()
		icon_center.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(icon_center)

		var icon_spec: String = str(d["icon"])
		var badge: Dictionary
		if icon_spec == "__sunrise_sun_disc__":
			badge = JapaneseUiTheme.make_woodblock_portrait(_make_sunrise_sun_disc_texture(), 44.0, 36.0, d["ring"] as Color, true, false)
		else:
			badge = _make_ink_icon_badge(icon_spec, 44.0, 36.0, d["ring"] as Color, true, false)
		var b_frame := badge["frame"] as PanelContainer
		icon_center.add_child(b_frame)
		_brush_icon_frames.append(b_frame)

		# Live circular radial cooldown sweep overlay (non-blocking)
		var sweep := _BrushCooldownSweep.new()
		sweep.set_anchors_preset(Control.PRESET_FULL_RECT)
		sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b_frame.add_child(sweep)
		_brush_sweep_controls.append(sweep)

		# Crisp corner key badge (5 / 6 / 7 / V)
		var hk_pill := PanelContainer.new()
		hk_pill.anchor_left = 1.0
		hk_pill.anchor_right = 1.0
		hk_pill.anchor_top = 0.0
		hk_pill.anchor_bottom = 0.0
		hk_pill.offset_left = -20.0
		hk_pill.offset_right = 2.0
		hk_pill.offset_top = -2.0
		hk_pill.offset_bottom = 17.0
		hk_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk_pill.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.08, 0.06, 0.09, 0.96), COL_GOLD_BRIGHT, 9, 1, 2, 0))
		btn.add_child(hk_pill)

		var hk_lbl := Label.new()
		hk_lbl.text = str(d["hk"])
		hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hk_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		JapaneseUiTheme.style_ui_bold_label(hk_lbl, 11, COL_GOLD_BRIGHT)
		hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk_pill.add_child(hk_lbl)

		var nl := Label.new()
		nl.text = str(d["short"])
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		JapaneseUiTheme.style_ui_bold_label(nl, 11, COL_HEADING)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_v.add_child(nl)

		var sl := Label.new()
		sl.text = "%d Духа" % bcost
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.clip_text = true
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		JapaneseUiTheme.style_ui_bold_label(sl, 10, COL_SPIRIT)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_v.add_child(sl)

		var cap_bkey: String = bkey
		btn.pressed.connect(func() -> void:
			_cancel_hud_target_mode()
			cam_input.start_brush_mode(cap_bkey)
			_play_click()
		)
		_brush_btns.append(btn)
		_brush_status_lbls.append(sl)

	# Burnished gold hairline separating the 4 Amaterasu Brushes from the Divine Gift of Sunmo [U]
	var sunmo_div := _make_hairline_v(Color(0.92, 0.78, 0.42, 0.55))
	sunmo_div.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_brush_medallions_row.add_child(sunmo_div)

	# 5th Divine Medallion: Goddess Sunmo's Gift («Дар Суньмо · 孫母の恵み» [U])
	var s_col := VBoxContainer.new()
	s_col.name = "SunmoGiftMedallionCol"
	s_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s_col.alignment = BoxContainer.ALIGNMENT_CENTER
	s_col.add_theme_constant_override("separation", 3)
	_brush_medallions_row.add_child(s_col)

	_sunmo_btn = Button.new()
	_sunmo_btn.name = "SunmoGiftButton"
	_sunmo_btn.custom_minimum_size = Vector2(56.0, 56.0)
	_sunmo_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sunmo_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sunmo_btn.focus_mode = Control.FOCUS_NONE
	_sunmo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bind_smart_tooltip(_sunmo_btn, {
		"title": "Дар Суньмо",
		"kanji": "孫母の恵み",
		"hotkey": "U",
		"cd": 180,
		"status": "Заблокировано",
		"status_col": COL_MUTED,
		"body": "Помогите племени Эдуя разгромить кочевников Шумонов. На 30с останавливает все сражения на карте.",
	})
	var s_empty := StyleBoxEmpty.new()
	_sunmo_btn.add_theme_stylebox_override("normal", s_empty)
	_sunmo_btn.add_theme_stylebox_override("hover", s_empty)
	_sunmo_btn.add_theme_stylebox_override("pressed", s_empty)
	_sunmo_btn.add_theme_stylebox_override("focus", s_empty)
	_sunmo_btn.add_theme_stylebox_override("disabled", s_empty)
	JapaneseUiTheme.attach_button_juice(_sunmo_btn, 1.08, 0.94)
	_sunmo_btn.pressed.connect(_try_cast_sunmo_gift)
	s_col.add_child(_sunmo_btn)

	_sunmo_ring_rect = TextureRect.new()
	_sunmo_ring_rect.texture = enso_tex
	_sunmo_ring_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sunmo_ring_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sunmo_ring_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sunmo_ring_rect.modulate = Color(0.98, 0.92, 0.72, 1.0)
	_sunmo_ring_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sunmo_btn.add_child(_sunmo_ring_rect)

	var s_center := CenterContainer.new()
	s_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	s_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sunmo_btn.add_child(s_center)

	var sunmo_art_tex := _load_ui_glyph("cmd_sunmo.png")
	if sunmo_art_tex == null:
		sunmo_art_tex = _make_sunmo_lotus_texture()
	var s_badge := JapaneseUiTheme.make_woodblock_portrait(sunmo_art_tex, 44.0, 36.0, Color(0.99, 0.90, 0.62, 1.0), true, false)
	_sunmo_icon_frame = s_badge["frame"] as PanelContainer
	s_center.add_child(_sunmo_icon_frame)

	_sunmo_sweep_ctrl = _BrushCooldownSweep.new()
	_sunmo_sweep_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sunmo_sweep_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sunmo_icon_frame.add_child(_sunmo_sweep_ctrl)

	var s_hk_pill := PanelContainer.new()
	s_hk_pill.anchor_left = 1.0
	s_hk_pill.anchor_right = 1.0
	s_hk_pill.anchor_top = 0.0
	s_hk_pill.anchor_bottom = 0.0
	s_hk_pill.offset_left = -20.0
	s_hk_pill.offset_right = 2.0
	s_hk_pill.offset_top = -2.0
	s_hk_pill.offset_bottom = 17.0
	s_hk_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_hk_pill.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.14, 0.11, 0.06, 0.96), Color(1.0, 0.92, 0.64, 1.0), 9, 1, 2, 0))
	_sunmo_btn.add_child(s_hk_pill)

	var s_hk_lbl := Label.new()
	s_hk_lbl.text = "U"
	s_hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_hk_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(s_hk_lbl, 11, Color(1.0, 0.96, 0.78))
	s_hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_hk_pill.add_child(s_hk_lbl)

	_sunmo_name_lbl = Label.new()
	_sunmo_name_lbl.text = "Суньмо"
	_sunmo_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sunmo_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sunmo_name_lbl.clip_text = true
	_sunmo_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	JapaneseUiTheme.style_ui_bold_label(_sunmo_name_lbl, 11, Color(1.0, 0.95, 0.80))
	_sunmo_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_col.add_child(_sunmo_name_lbl)

	_sunmo_status_lbl = Label.new()
	_sunmo_status_lbl.text = "Закрыт"
	_sunmo_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sunmo_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sunmo_status_lbl.clip_text = true
	_sunmo_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	JapaneseUiTheme.style_ui_bold_label(_sunmo_status_lbl, 10, COL_MUTED)
	_sunmo_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_col.add_child(_sunmo_status_lbl)


func _build_multiplayer_chat_overlay() -> void:
	_chat_root = VBoxContainer.new()
	_chat_root.name = "MultiplayerChatOverlay"
	_chat_root.anchor_left = 0.0
	_chat_root.anchor_right = 0.0
	_chat_root.anchor_top = 1.0
	_chat_root.anchor_bottom = 1.0
	_chat_root.offset_left = 12.0
	_chat_root.offset_right = 372.0
	_chat_root.offset_top = -356.0
	_chat_root.offset_bottom = -242.0
	_chat_root.alignment = BoxContainer.ALIGNMENT_END
	_chat_root.add_theme_constant_override("separation", 4)
	_chat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_root.visible = _is_net_in_game()
	_root.add_child(_chat_root)

	_chat_log_panel = PanelContainer.new()
	_chat_log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_log_panel.modulate.a = 0.0
	_chat_log_panel.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.05, 0.045, 0.065, 0.80), COL_GOLD_SOFT, 6, 1, 8, 5))
	_chat_root.add_child(_chat_log_panel)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.scroll_active = false
	_chat_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_log.add_theme_font_size_override("normal_font_size", 13)
	_chat_log.add_theme_font_size_override("bold_font_size", 13)
	_chat_log_panel.add_child(_chat_log)

	_chat_input_panel = PanelContainer.new()
	_chat_input_panel.visible = false
	_chat_input_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_chat_input_panel.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.06, 0.052, 0.08, 0.96), COL_GOLD_BRIGHT, 6, 1, 8, 5))
	_chat_root.add_child(_chat_input_panel)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Сообщение союзникам и сопернику..."
	_chat_input.max_length = 240
	_chat_input.add_theme_font_size_override("font_size", 13)
	_chat_input.add_theme_color_override("font_color", COL_HEADING)
	_chat_input.text_submitted.connect(_on_chat_text_submitted)
	_chat_input.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey:
			var ke := ev as InputEventKey
			if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
				_close_chat_input()
				get_viewport().set_input_as_handled()
	)
	_chat_input_panel.add_child(_chat_input)


func _build_hero_and_clan_quick_strip() -> void:
	_hero_quick_strip = HBoxContainer.new()
	_hero_quick_strip.name = "HeroAndClanQuickStrip"
	_hero_quick_strip.anchor_left = 0.5
	_hero_quick_strip.anchor_right = 0.5
	_hero_quick_strip.anchor_top = 1.0
	_hero_quick_strip.anchor_bottom = 1.0
	_hero_quick_strip.offset_left = -460.0
	_hero_quick_strip.offset_right = 460.0
	_hero_quick_strip.offset_top = -294.0
	_hero_quick_strip.offset_bottom = -240.0
	_hero_quick_strip.add_theme_constant_override("separation", 8)
	_hero_quick_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hero_quick_strip)

	_quick_idle_btn = Button.new()
	_quick_idle_btn.name = "IdleVillagerMedallion"
	_quick_idle_btn.custom_minimum_size = Vector2(54.0, 54.0)
	_quick_idle_btn.tooltip_text = "Свободные крестьяне [.]"
	JapaneseUiTheme.apply_urushi_button(_quick_idle_btn, Color.WHITE, 4, 4, false, true)
	_quick_idle_btn.pressed.connect(_macro_select_idle_villager)
	_hero_quick_strip.add_child(_quick_idle_btn)

	var v_center := CenterContainer.new()
	v_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	v_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_idle_btn.add_child(v_center)
	var v_badge := _make_ink_icon_badge("icons/unit_villager.png", 42.0, 36.0, COL_GOLD_LINE, false, false)
	v_center.add_child(v_badge["frame"])

	_quick_idle_badge = PanelContainer.new()
	_quick_idle_badge.anchor_left = 1.0
	_quick_idle_badge.anchor_right = 1.0
	_quick_idle_badge.anchor_top = 0.0
	_quick_idle_badge.anchor_bottom = 0.0
	_quick_idle_badge.offset_left = -22.0
	_quick_idle_badge.offset_right = 3.0
	_quick_idle_badge.offset_top = -3.0
	_quick_idle_badge.offset_bottom = 16.0
	_quick_idle_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_idle_badge.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.76, 0.19, 0.14, 0.96), COL_GOLD_BRIGHT, 8, 1, 4, 0))
	_quick_idle_btn.add_child(_quick_idle_badge)

	_quick_idle_badge_lbl = Label.new()
	_quick_idle_badge_lbl.text = "0"
	_quick_idle_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quick_idle_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_quick_idle_badge_lbl, 11, Color(1.0, 0.96, 0.86))
	_quick_idle_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_idle_badge.add_child(_quick_idle_badge_lbl)

	_quick_hero_host = HBoxContainer.new()
	_quick_hero_host.name = "LegendaryHeroMedallions"
	_quick_hero_host.add_theme_constant_override("separation", 8)
	_quick_hero_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_quick_strip.add_child(_quick_hero_host)


# =============================================================================
# 5. Ultra-Readable Sunlit Cream Washi Karma Scroll Modal ([K])
#    Dead-centered (fade-only reveal!), flanked by carved cedar Jiku rollers,
#    with bold dark Sumi ink (#1A130E) on sunlit cream/tinted parchment plaques.
# =============================================================================

func _build_karma_scroll_modal() -> void:
	_karma_modal = Control.new()
	_karma_modal.name = "KitsuneOniKarmaModal"
	_karma_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_karma_modal.theme = JapaneseUiTheme.create_master_theme()
	_karma_modal.visible = false
	_karma_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_karma_modal)

	var backdrop := Button.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.focus_mode = Control.FOCUS_NONE
	var bd_st := StyleBoxFlat.new()
	bd_st.bg_color = Color(0.025, 0.022, 0.036, 0.78)
	backdrop.add_theme_stylebox_override("normal", bd_st)
	backdrop.add_theme_stylebox_override("hover", bd_st)
	backdrop.add_theme_stylebox_override("pressed", bd_st)
	backdrop.add_theme_stylebox_override("focus", bd_st)
	backdrop.pressed.connect(close_karma_modal)
	_karma_modal.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_karma_modal.add_child(center)

	# Flanked by vertical carved cedar scroll rollers (scroll_jiku_cap.png)
	var scroll_wrap := HBoxContainer.new()
	scroll_wrap.add_theme_constant_override("separation", -4)
	scroll_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(scroll_wrap)
	_karma_scroll_wrap = scroll_wrap

	scroll_wrap.add_child(JapaneseUiTheme.make_jiku_roller(26.0))

	_karma_scroll_card = PanelContainer.new()
	_karma_scroll_card.custom_minimum_size = Vector2(1080.0, 680.0)
	_karma_scroll_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_karma_scroll_card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_washi_scroll(30, 22, Color.WHITE))
	scroll_wrap.add_child(_karma_scroll_card)

	scroll_wrap.add_child(JapaneseUiTheme.make_jiku_roller(26.0))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	_karma_scroll_card.add_child(root_v)

	# --- Sunlit Washi Header ---
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	root_v.add_child(head)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(44.0, 44.0), -6.0))
	head.add_child(_make_hanko_seal("狐", JapaneseUiTheme.COL_INDIGO_INK, Color(0.95, 0.90, 0.78, 0.98), JapaneseUiTheme.COL_INDIGO_INK))

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 2)
	head.add_child(title_v)

	_karma_modal_title = Label.new()
	_karma_modal_title.text = "Богиня Кицунэ  0 / 500   ↔   Демон Они  0 / 500"
	_karma_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_display_label(_karma_modal_title, 22, JapaneseUiTheme.COL_SUMI_INK, false)
	title_v.add_child(_karma_modal_title)

	var sub := Label.new()
	sub.text = "Два пути Сэнгоку: возвышая одну силу, вы ослабляете другую"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_sumi_label(sub, 14, JapaneseUiTheme.COL_SUMI_SUB, false)
	title_v.add_child(sub)

	head.add_child(_make_hanko_seal("鬼", JapaneseUiTheme.COL_CRIMSON_INK, Color(0.97, 0.89, 0.86, 0.98), JapaneseUiTheme.COL_CRIMSON_INK))
	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(44.0, 44.0), 6.0))

	var close_btn := _make_compact_btn("Закрыть", "", Vector2(116, 38), COL_VERMILION_BG, 14, false, false)
	JapaneseUiTheme.apply_hanko_button(close_btn, 16, 6, Color.WHITE, true)
	close_btn.pressed.connect(func() -> void:
		close_karma_modal()
		_play_click()
	)
	head.add_child(close_btn)

	root_v.add_child(JapaneseUiTheme.make_brush_divider(10.0, Color(0.68, 0.36, 0.14, 0.90)))

	# --- 3-Column Triptych ---
	var triptych := HBoxContainer.new()
	triptych.size_flags_vertical = Control.SIZE_EXPAND_FILL
	triptych.add_theme_constant_override("separation", 14)
	root_v.add_child(triptych)

	# Left Portrait: Goddess Kitsune on sunlit cream plaque
	triptych.add_child(_make_karma_portrait_frame(
		"res://assets/branding/art_kitsune.png",
		"九尾の狐 · Путь Света",
		"Богиня Кицунэ",
		JapaneseUiTheme.COL_AMBER_INK,
		Color(0.985, 0.955, 0.885, 0.98),
		JapaneseUiTheme.COL_INDIGO_INK
	))

	# Center Stage: Dual Live Vertical Gauges + 5 Kitsune & 5 Oni Bright Parchment Plaques
	var stage := HBoxContainer.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_theme_constant_override("separation", 12)
	triptych.add_child(stage)

	var k_side := HBoxContainer.new()
	k_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	k_side.add_theme_constant_override("separation", 8)
	stage.add_child(k_side)

	var k_gauge_col := _make_modal_vertical_gauge(COL_KITSUNE, JapaneseUiTheme.COL_AMBER_INK)
	k_side.add_child(k_gauge_col["root"])
	_karma_modal_k_fill = k_gauge_col["fill"] as ColorRect

	var k_stack := VBoxContainer.new()
	k_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	k_stack.add_theme_constant_override("separation", 7)
	k_side.add_child(k_stack)

	_karma_k_plaques.clear()
	for m in KITSUNE_MILESTONES:
		var plaque := _make_karma_milestone_plaque(int(m["tier"]), str(m["title"]), str(m["sub"]), true, str(m.get("tip", "")))
		k_stack.add_child(plaque["panel"])
		_karma_k_plaques.append(plaque)

	var o_side := HBoxContainer.new()
	o_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	o_side.add_theme_constant_override("separation", 8)
	stage.add_child(o_side)

	var o_stack := VBoxContainer.new()
	o_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	o_stack.add_theme_constant_override("separation", 7)
	o_side.add_child(o_stack)

	_karma_o_plaques.clear()
	for m in ONI_MILESTONES:
		var plaque := _make_karma_milestone_plaque(int(m["tier"]), str(m["title"]), str(m["sub"]), false, str(m.get("tip", "")))
		o_stack.add_child(plaque["panel"])
		_karma_o_plaques.append(plaque)

	var o_gauge_col := _make_modal_vertical_gauge(COL_ONI, JapaneseUiTheme.COL_CRIMSON_INK)
	o_side.add_child(o_gauge_col["root"])
	_karma_modal_o_fill = o_gauge_col["fill"] as ColorRect

	# Right Portrait: Demon Oni on sunlit rose-cream plaque
	triptych.add_child(_make_karma_portrait_frame(
		"res://assets/branding/art_oni.png",
		"鬼王の道 · Путь Тьмы",
		"Демон Они",
		JapaneseUiTheme.COL_CRIMSON_INK,
		Color(0.980, 0.935, 0.915, 0.98),
		JapaneseUiTheme.COL_CRIMSON_INK
	))

	# --- Ultra-Readable Warm Parchment Footer Rules Strip (dark Sumi ink on #EFE3C8!) ---
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.925, 0.875, 0.772, 0.96), Color(0.58, 0.44, 0.24, 0.78), 7, 1, 14, 10))
	root_v.add_child(footer)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 5)
	footer.add_child(fv)

	var rule_lines := [
		{ "prefix": "狐 Путь Кицунэ: ", "hex": "1e3e72", "body": "квесты долины (+100..+120), помощь хуторам (+28..+38), молитва на Алтаре (+24..+30), Святилища Дзиндзя (+35), Сохэи и Ямабуси (+15), Дзумамото (+50)." },
		{ "prefix": "鬼 Путь Они: ", "hex": "8b1b12", "body": "убийство крестьян (+18), разграбление мирных хуторов (+10..+18), Казармы Демонов (+20), призыв демонов (+6) и Демон Онидзюцу (+55)." },
		{ "prefix": "律 Равновесие: ", "hex": "6e4808", "body": "рост одной шкалы снижает другую. При падении ниже рубежа дары изымаются обратно, а дарованные отряды переходят на сторону врага." },
	]
	for rl in rule_lines:
		var rlbl := RichTextLabel.new()
		rlbl.bbcode_enabled = true
		rlbl.fit_content = true
		rlbl.scroll_active = false
		rlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rlbl.add_theme_font_size_override("normal_font_size", 13)
		rlbl.add_theme_font_size_override("bold_font_size", 13)
		rlbl.text = "[color=#%s][b]%s[/b][/color][color=#1a130e]%s[/color]" % [str(rl["hex"]), str(rl["prefix"]), str(rl["body"])]
		fv.add_child(rlbl)


func _make_hanko_seal(kanji: String, border_col: Color, bg_col: Color, text_col: Color = COL_HEADING) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(40.0, 40.0)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", _make_lacquer_style(bg_col, border_col, 7, 2, 2, 2))
	var l := Label.new()
	l.text = kanji
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		l.add_theme_font_override("font", kf)
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", text_col)
	p.add_child(l)
	return p


func _make_karma_portrait_frame(
	art_path: String,
	kanji_caption: String,
	title_caption: String,
	border_col: Color,
	bg_col: Color,
	accent_col: Color
) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(186.0, 0.0)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", _make_lacquer_style(bg_col, border_col, 8, 2, 8, 8))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	frame.add_child(vb)

	var img_box := PanelContainer.new()
	img_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img_box.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.94, 0.89, 0.80, 0.98), border_col, 6, 1, 3, 3))
	vb.add_child(img_box)

	var tr := _make_icon_rect(art_path, Vector2(166, 236))
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img_box.add_child(tr)

	var k_lbl := Label.new()
	k_lbl.text = kanji_caption
	k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(k_lbl, 14, accent_col)
	vb.add_child(k_lbl)

	var t_lbl := Label.new()
	t_lbl.text = title_caption
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_sumi_label(t_lbl, 13, JapaneseUiTheme.COL_SUMI_SUB, true)
	vb.add_child(t_lbl)

	return frame


func _make_modal_vertical_gauge(fill_col: Color, border_col: Color) -> Dictionary:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(30.0, 0.0)
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)

	var top_tag := Label.new()
	top_tag.text = "500"
	top_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_sumi_label(top_tag, 12, JapaneseUiTheme.COL_SUMI_INK, true)
	col.add_child(top_tag)

	var track := Panel.new()
	track.custom_minimum_size = Vector2(18.0, 0.0)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	track.clip_contents = true
	var tst := StyleBoxFlat.new()
	tst.bg_color = Color(0.86, 0.80, 0.69, 0.96)
	tst.border_color = border_col
	tst.set_border_width_all(2)
	tst.set_corner_radius_all(5)
	track.add_theme_stylebox_override("panel", tst)
	col.add_child(track)

	var fill := ColorRect.new()
	fill.color = fill_col
	fill.anchor_left = 0.0
	fill.anchor_right = 1.0
	fill.anchor_bottom = 1.0
	fill.anchor_top = 1.0
	fill.offset_left = 2.0
	fill.offset_right = -2.0
	fill.offset_top = 0.0
	fill.offset_bottom = -2.0
	track.add_child(fill)

	for frac in [0.2, 0.4, 0.6, 0.8]:
		var mark := ColorRect.new()
		mark.color = Color(0.24, 0.18, 0.12, 0.40)
		mark.anchor_left = 0.0
		mark.anchor_right = 1.0
		mark.anchor_top = frac
		mark.anchor_bottom = frac
		mark.offset_top = 0.0
		mark.offset_bottom = 1.0
		track.add_child(mark)

	var bot_tag := Label.new()
	bot_tag.text = "0"
	bot_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_sumi_label(bot_tag, 12, JapaneseUiTheme.COL_SUMI_SUB, true)
	col.add_child(bot_tag)

	return { "root": col, "fill": fill }


func _make_karma_milestone_plaque(tier: int, title: String, sub: String, is_kitsune: bool, tip_body: String = "") -> Dictionary:
	# Bright warm cream/tinted parchment plaques with bold dark sumi ink (#1A130E) — ZERO dark-on-dark mud!
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP

	var accent_ink: Color = JapaneseUiTheme.COL_INDIGO_INK if is_kitsune else JapaneseUiTheme.COL_CRIMSON_INK
	var idle_bg: Color = Color(0.955, 0.916, 0.835, 0.96) if is_kitsune else Color(0.955, 0.905, 0.875, 0.96)
	var idle_st := _make_lacquer_style(idle_bg, Color(0.58, 0.47, 0.32, 0.65), 7, 1, 10, 5)

	var next_bg: Color = Color(0.992, 0.968, 0.900, 1.0) if is_kitsune else Color(0.992, 0.935, 0.912, 1.0)
	var next_st := _make_lacquer_style(next_bg, accent_ink, 7, 2, 10, 5)

	var lit_bg: Color = Color(0.995, 0.945, 0.775, 1.0) if is_kitsune else Color(0.990, 0.875, 0.845, 1.0)
	var lit_st := _make_lacquer_style(lit_bg, accent_ink, 7, 2, 10, 5)
	p.add_theme_stylebox_override("panel", idle_st)

	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)

	var mark := Label.new()
	mark.text = str(tier)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(mark, 15, accent_ink)
	top.add_child(mark)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.clip_text = false
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_sumi_label(t_lbl, 13, JapaneseUiTheme.COL_SUMI_INK, true)
	t_lbl.add_theme_constant_override("line_spacing", -1)
	top.add_child(t_lbl)

	var next_pill := PanelContainer.new()
	next_pill.visible = false
	next_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	next_pill.add_theme_stylebox_override("panel", _make_lacquer_style(accent_ink, accent_ink, 5, 1, 6, 1))
	top.add_child(next_pill)

	var next_lbl := Label.new()
	next_lbl.text = "ДАЛЕЕ"
	next_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(next_lbl, 10, Color(1.0, 0.97, 0.90))
	next_pill.add_child(next_lbl)

	var chk := Label.new()
	chk.text = "✓"
	chk.visible = false
	chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(chk, 16, accent_ink)
	top.add_child(chk)

	var s_lbl := Label.new()
	s_lbl.text = sub
	s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_sumi_label(s_lbl, 11, JapaneseUiTheme.COL_SUMI_SUB, false)
	s_lbl.add_theme_constant_override("line_spacing", -1)
	vb.add_child(s_lbl)

	var full_tip: String = tip_body if not tip_body.is_empty() else ("%s\n%s" % [title, sub])
	_bind_smart_tooltip(p, {
		"title": "%s · Рубеж %d" % ["Богиня Кицунэ" if is_kitsune else "Демон Они", tier],
		"kanji": "狐" if is_kitsune else "鬼",
		"icon": "ic_spirit.png" if is_kitsune else "ic_fire.png",
		"body": full_tip,
	})

	return {
		"panel": p,
		"tier": tier,
		"check": chk,
		"next_pill": next_pill,
		"title": t_lbl,
		"idle_st": idle_st,
		"next_st": next_st,
		"lit_st": lit_st,
		"accent_ink": accent_ink,
	}


func open_karma_modal() -> void:
	if _karma_modal == null:
		return
	_karma_modal.visible = true
	_refresh_karma_modal_from_lp(world.get_local_player_dict() if world != null else {})
	# Fade-only centered reveal — ZERO scale pivot offset bug!
	JapaneseUiTheme.reveal_modal_centered(_karma_scroll_wrap if _karma_scroll_wrap != null else _karma_scroll_card, 0.16)


func close_karma_modal() -> void:
	if _karma_modal != null:
		_karma_modal.visible = false


func toggle_karma_modal() -> void:
	if _karma_modal == null:
		return
	if _karma_modal.visible:
		close_karma_modal()
	else:
		open_karma_modal()


func _refresh_karma_modal_from_lp(lp: Dictionary) -> void:
	var align: float = clampf(float(lp.get("alignment", 0.0)), -600.0, 600.0)
	var k_val: float = clampf(float(lp.get("kitsune_karma", maxf(0.0, align))), 0.0, 600.0)
	var o_val: float = clampf(float(lp.get("oni_karma", maxf(0.0, -align))), 0.0, 600.0)
	var k_int: int = int(round(k_val))
	var o_int: int = int(round(o_val))

	if _karma_k_fill_mini != null:
		_karma_k_fill_mini.anchor_top = 1.0 - clampf(k_val / 500.0, 0.0, 1.0)
	if _karma_o_fill_mini != null:
		_karma_o_fill_mini.anchor_top = 1.0 - clampf(o_val / 500.0, 0.0, 1.0)
	if _karma_k_lbl_mini != null:
		_karma_k_lbl_mini.text = str(k_int)
	if _karma_o_lbl_mini != null:
		_karma_o_lbl_mini.text = str(o_int)
	if _karma_tier_lbl != null:
		if k_val >= 100.0:
			_karma_tier_lbl.text = "狐 Кицунэ"
			_karma_tier_lbl.add_theme_color_override("font_color", COL_KITSUNE)
		elif o_val >= 200.0:
			_karma_tier_lbl.text = "鬼 Они"
			_karma_tier_lbl.add_theme_color_override("font_color", COL_ONI)
		elif o_val >= 100.0:
			_karma_tier_lbl.text = "Тень Они"
			_karma_tier_lbl.add_theme_color_override("font_color", Color(0.92, 0.48, 0.44))
		else:
			_karma_tier_lbl.text = "Баланс"
			_karma_tier_lbl.add_theme_color_override("font_color", COL_IVORY)

	if _karma_modal_title != null:
		_karma_modal_title.text = "Богиня Кицунэ  %d / 500   ↔   Демон Они  %d / 500" % [k_int, o_int]
	if _karma_modal_k_fill != null:
		_karma_modal_k_fill.anchor_top = 1.0 - clampf(k_val / 500.0, 0.0, 1.0)
	if _karma_modal_o_fill != null:
		_karma_modal_o_fill.anchor_top = 1.0 - clampf(o_val / 500.0, 0.0, 1.0)

	_apply_karma_plaque_states(_karma_k_plaques, k_val, true)
	_apply_karma_plaque_states(_karma_o_plaques, o_val, false)


func _apply_karma_plaque_states(plaques: Array[Dictionary], score: float, _is_kitsune: bool) -> void:
	var next_tier: int = -1
	for pq in plaques:
		var t: int = int(pq["tier"])
		if score < float(t):
			if next_tier < 0 or t < next_tier:
				next_tier = t

	for pq in plaques:
		var t: int = int(pq["tier"])
		var panel := pq["panel"] as PanelContainer
		var chk := pq["check"] as Label
		var npill := pq["next_pill"] as PanelContainer
		var title_lbl := pq["title"] as Label
		var accent_ink: Color = pq["accent_ink"] as Color
		var reached: bool = score >= float(t)
		var is_next: bool = (not reached) and (t == next_tier)

		if reached:
			panel.add_theme_stylebox_override("panel", pq["lit_st"] as StyleBoxFlat)
			panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
			chk.visible = true
			npill.visible = false
			title_lbl.add_theme_color_override("font_color", accent_ink)
		elif is_next:
			panel.add_theme_stylebox_override("panel", pq["next_st"] as StyleBoxFlat)
			panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
			chk.visible = false
			npill.visible = true
			title_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_INK)
		else:
			panel.add_theme_stylebox_override("panel", pq["idle_st"] as StyleBoxFlat)
			panel.modulate = Color(0.96, 0.94, 0.90, 0.94)
			chk.visible = false
			npill.visible = false
			title_lbl.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_INK)


# =============================================================================
# 6. Training Sandbox Spawner Panel (STARTS COLLAPSED for 100% Open Battlefield!)
# =============================================================================

func _build_training_sandbox_panel() -> void:
	_sandbox_expanded = false
	_sandbox_toggle_btn = _make_compact_btn(Loc.t("Песочница ▸", "Sandbox ▸"), "icons/age_sengoku.png", Vector2(168, 36), Color(0.16, 0.13, 0.08, 0.95), 14, true, false)
	_sandbox_toggle_btn.set_meta("_loc_dynamic", true)
	JapaneseUiTheme.apply_urushi_button(_sandbox_toggle_btn, Color(1.06, 0.98, 0.84), 12, 5, true, true)
	_sandbox_toggle_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_sandbox_toggle_btn.offset_left = -180
	_sandbox_toggle_btn.offset_right = -12
	_sandbox_toggle_btn.offset_top = 72
	_sandbox_toggle_btn.offset_bottom = 108
	_sandbox_toggle_btn.tooltip_text = "Открыть или свернуть панель тренировки [F2]"
	_sandbox_toggle_btn.pressed.connect(_toggle_sandbox_panel)
	_root.add_child(_sandbox_toggle_btn)

	_sandbox_panel = PanelContainer.new()
	_sandbox_panel.name = "TrainingSandboxPanel"
	_sandbox_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_sandbox_panel.offset_left = -504
	_sandbox_panel.offset_right = -12
	_sandbox_panel.offset_top = 112
	_sandbox_panel.offset_bottom = 560
	_sandbox_panel.visible = false
	_sandbox_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_sandbox_panel.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(14, 12, Color(1.0, 1.0, 1.0, 0.97)))
	_root.add_child(_sandbox_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	_sandbox_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var h_lbl := Label.new()
	h_lbl.text = "Песочница"
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(h_lbl, 16, COL_GOLD_BRIGHT, false)
	hdr.add_child(h_lbl)
	_sandbox_hint_lbl = Label.new()
	_sandbox_hint_lbl.set_meta("_loc_dynamic", true)
	_sandbox_hint_lbl.text = Loc.t("Спавн в центре экрана", "Spawn at screen center")
	_sandbox_hint_lbl.add_theme_font_size_override("font_size", 12)
	_sandbox_hint_lbl.add_theme_color_override("font_color", COL_MUTED)
	hdr.add_child(_sandbox_hint_lbl)

	# Clean Ally / Enemy + x1 / x5 row (ZERO parenthetical clutter!)
	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 6)
	vb.add_child(team_row)

	_sandbox_team_ally_btn = _make_compact_btn("Союзник", "", Vector2(0, 32), Color(0.10, 0.18, 0.34, 0.94), 13, true, false)
	_sandbox_team_ally_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_team_ally_btn.pressed.connect(func() -> void:
		_sandbox_team = 0
		_refresh_sandbox_team_and_batch_buttons()
		_play_click()
	)
	team_row.add_child(_sandbox_team_ally_btn)

	_sandbox_team_enemy_btn = _make_compact_btn("Враг", "", Vector2(0, 32), Color(0.32, 0.10, 0.12, 0.94), 13, false, false)
	_sandbox_team_enemy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_team_enemy_btn.pressed.connect(func() -> void:
		_sandbox_team = 1
		_refresh_sandbox_team_and_batch_buttons()
		_play_click()
	)
	team_row.add_child(_sandbox_team_enemy_btn)

	_sandbox_batch_1_btn = _make_compact_btn("×1", "", Vector2(44, 32), COL_LACQUER_CARD, 13, true, false)
	_sandbox_batch_1_btn.tooltip_text = "Призывать по 1 воину"
	_sandbox_batch_1_btn.pressed.connect(func() -> void:
		_sandbox_batch_count = 1
		_refresh_sandbox_team_and_batch_buttons()
		_play_click()
	)
	team_row.add_child(_sandbox_batch_1_btn)

	_sandbox_batch_5_btn = _make_compact_btn("×5", "", Vector2(40, 32), COL_LACQUER_CARD, 13, false, false)
	_sandbox_batch_5_btn.tooltip_text = "Призывать сразу по 5 воинов"
	_sandbox_batch_5_btn.pressed.connect(func() -> void:
		_sandbox_batch_count = 5
		_refresh_sandbox_team_and_batch_buttons()
		_play_click()
	)
	team_row.add_child(_sandbox_batch_5_btn)

	_sandbox_cmd_btn = _make_compact_btn("★ Командир", "", Vector2(114, 32), Color(0.19, 0.14, 0.06, 0.94), 12, false, false)
	_sandbox_cmd_btn.tooltip_text = "Создавать воина как Командира отряда (с флагом Сасимоно и аурой; для Даймё — Генерал Даймё с Аурой Бусидо +20% АТК)"
	_sandbox_cmd_btn.pressed.connect(func() -> void:
		_sandbox_as_commander = not _sandbox_as_commander
		_refresh_sandbox_team_and_batch_buttons()
		_rebuild_sandbox_unit_grid()
		_play_click()
	)
	team_row.add_child(_sandbox_cmd_btn)
	_refresh_sandbox_team_and_batch_buttons()

	# Quick actions grid (3x3 = 9 crisp buttons, zero clipping!)
	var qa_grid := GridContainer.new()
	qa_grid.columns = 3
	qa_grid.add_theme_constant_override("h_separation", 5)
	qa_grid.add_theme_constant_override("v_separation", 5)
	vb.add_child(qa_grid)

	var b_res := _make_compact_btn("+5000 Рес", "", Vector2(0, 27), Color(0.13, 0.18, 0.12, 0.94), 11, false, false)
	b_res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_res.pressed.connect(func() -> void:
		_sandbox_quick_resources()
		_play_click()
	)
	qa_grid.add_child(b_res)

	var b_age := _make_compact_btn("Эпоха IV", "", Vector2(0, 27), Color(0.20, 0.16, 0.08, 0.94), 11, false, false)
	b_age.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_age.pressed.connect(func() -> void:
		_sandbox_quick_age4()
		_play_click()
	)
	qa_grid.add_child(b_age)

	var b_spr := _make_compact_btn("Дух MAX", "", Vector2(0, 27), Color(0.08, 0.19, 0.21, 0.94), 11, false, false)
	b_spr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_spr.pressed.connect(func() -> void:
		_sandbox_quick_spirit_max()
		_play_click()
	)
	qa_grid.add_child(b_spr)

	var b_kit := _make_compact_btn("+100 Кицунэ", "", Vector2(0, 27), Color(0.23, 0.18, 0.07, 0.94), 11, false, false)
	b_kit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kit.pressed.connect(func() -> void:
		_sandbox_quick_karma(100.0)
		_play_click()
	)
	qa_grid.add_child(b_kit)

	var b_oni := _make_compact_btn("+100 Они", "", Vector2(0, 27), Color(0.26, 0.08, 0.09, 0.94), 11, false, false)
	b_oni.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_oni.pressed.connect(func() -> void:
		_sandbox_quick_karma(-100.0)
		_play_click()
	)
	qa_grid.add_child(b_oni)

	var b_kreset := _make_compact_btn("Сброс кармы", "", Vector2(0, 27), Color(0.16, 0.14, 0.12, 0.94), 11, false, false)
	b_kreset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kreset.tooltip_text = "Обнулить карму Кицунэ и Они (0 / 0)"
	b_kreset.pressed.connect(func() -> void:
		_sandbox_quick_reset_karma()
		_play_click()
	)
	qa_grid.add_child(b_kreset)

	var b_cdreset := _make_compact_btn("Сброс КД", "", Vector2(0, 27), Color(0.11, 0.16, 0.24, 0.94), 11, false, false)
	b_cdreset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cdreset.tooltip_text = "Сбросить перезарядки всех умений героев и Кисти + полная мана"
	b_cdreset.pressed.connect(func() -> void:
		_sandbox_quick_reset_cooldowns()
		_play_click()
	)
	qa_grid.add_child(b_cdreset)

	var b_del := _make_compact_btn("Удалить выбранных", "", Vector2(0, 27), COL_VERMILION_BG, 10, false, false)
	b_del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_del.tooltip_text = "Удалить выделенных юнитов с поля"
	b_del.pressed.connect(func() -> void:
		_sandbox_quick_delete_selected()
		_play_click()
	)
	qa_grid.add_child(b_del)

	_sandbox_ai_btn = _make_compact_btn(Loc.t("ИИ: Выкл", "AI: Off"), "", Vector2(0, 27), Color(0.14, 0.13, 0.19, 0.94), 11, false, false)
	_sandbox_ai_btn.set_meta("_loc_dynamic", true)
	_sandbox_ai_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_ai_btn.pressed.connect(func() -> void:
		_sandbox_ai_enabled = not _sandbox_ai_enabled
		_sandbox_ai_btn.text = Loc.t("ИИ: Вкл", "AI: On") if _sandbox_ai_enabled else Loc.t("ИИ: Выкл", "AI: Off")
		_apply_button_styles(_sandbox_ai_btn, Color(0.14, 0.13, 0.19, 0.94), COL_GOLD_SOFT, 6, 1, 6, 4, _sandbox_ai_enabled)
		_sandbox_quick_toggle_ai(_sandbox_ai_enabled)
		_play_click()
	)
	qa_grid.add_child(_sandbox_ai_btn)

	vb.add_child(JapaneseUiTheme.make_brush_divider(6.0, Color(0.95, 0.82, 0.45, 0.78)))

	# Categorized Unit Spawner Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	vb.add_child(tab_row)

	_sandbox_tab_btns.clear()
	for ci in range(SANDBOX_UNIT_CATEGORIES.size()):
		var cat: Dictionary = SANDBOX_UNIT_CATEGORIES[ci]
		var tb := _make_compact_btn(Loc.meta_name(cat), "", Vector2(0, 26), COL_LACQUER_CARD, 11, ci == _sandbox_cat_idx, false)
		tb.set_meta("_loc_dynamic", true)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_ci: int = ci
		tb.pressed.connect(func() -> void:
			_sandbox_cat_idx = cap_ci
			_rebuild_sandbox_unit_grid()
			_play_click()
		)
		tab_row.add_child(tb)
		_sandbox_tab_btns.append(tb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_sandbox_unit_grid = GridContainer.new()
	_sandbox_unit_grid.columns = 2
	_sandbox_unit_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_unit_grid.add_theme_constant_override("h_separation", 6)
	_sandbox_unit_grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_sandbox_unit_grid)

	_rebuild_sandbox_unit_grid()


func _toggle_sandbox_panel() -> void:
	if _sandbox_panel == null or _sandbox_toggle_btn == null:
		return
	_sandbox_expanded = not _sandbox_expanded
	_sandbox_panel.visible = _sandbox_expanded
	_sandbox_toggle_btn.text = Loc.t("Песочница ▾", "Sandbox ▾") if _sandbox_expanded else Loc.t("Песочница ▸", "Sandbox ▸")
	_update_responsive_layout()
	_play_click()


func _refresh_sandbox_team_and_batch_buttons() -> void:
	if _sandbox_team_ally_btn != null:
		var ally_on: bool = (_sandbox_team == 0)
		_apply_button_styles(_sandbox_team_ally_btn, Color(0.11, 0.22, 0.42, 0.96) if ally_on else Color(0.08, 0.11, 0.18, 0.90), COL_GOLD_BRIGHT if ally_on else COL_GOLD_SOFT, 6, 2 if ally_on else 1, 6, 4, false)
		_sandbox_team_ally_btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT if ally_on else COL_MUTED)
	if _sandbox_team_enemy_btn != null:
		var en_on: bool = (_sandbox_team == 1)
		_apply_button_styles(_sandbox_team_enemy_btn, Color(0.38, 0.10, 0.12, 0.96) if en_on else Color(0.15, 0.08, 0.10, 0.90), COL_ONI if en_on else COL_GOLD_SOFT, 6, 2 if en_on else 1, 6, 4, false)
		_sandbox_team_enemy_btn.add_theme_color_override("font_color", Color(1.0, 0.84, 0.82) if en_on else COL_MUTED)
	if _sandbox_batch_1_btn != null:
		_apply_button_styles(_sandbox_batch_1_btn, COL_LACQUER_CARD, COL_GOLD_SOFT, 6, 1, 4, 4, _sandbox_batch_count == 1)
	if _sandbox_batch_5_btn != null:
		_apply_button_styles(_sandbox_batch_5_btn, COL_LACQUER_CARD, COL_GOLD_SOFT, 6, 1, 4, 4, _sandbox_batch_count == 5)
	if _sandbox_cmd_btn != null:
		var cmd_on: bool = _sandbox_as_commander
		_apply_button_styles(_sandbox_cmd_btn, Color(0.28, 0.19, 0.06, 0.98) if cmd_on else Color(0.14, 0.11, 0.07, 0.90), COL_GOLD_BRIGHT if cmd_on else COL_GOLD_SOFT, 6, 2 if cmd_on else 1, 6, 4, false)
		_sandbox_cmd_btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT if cmd_on else COL_MUTED)


func _rebuild_sandbox_unit_grid() -> void:
	if _sandbox_unit_grid == null:
		return
	for ci in range(_sandbox_tab_btns.size()):
		var active: bool = (ci == _sandbox_cat_idx)
		_apply_button_styles(_sandbox_tab_btns[ci], COL_LACQUER_CARD, COL_GOLD_SOFT, 6, 1, 6, 3, active)

	for c in _sandbox_unit_grid.get_children():
		c.queue_free()

	var cat: Dictionary = SANDBOX_UNIT_CATEGORIES[clampi(_sandbox_cat_idx, 0, SANDBOX_UNIT_CATEGORIES.size() - 1)]
	var keys: Array = cat["keys"]
	var is_bldgs: bool = bool(cat.get("is_buildings", false))
	if _sandbox_hint_lbl != null:
		_sandbox_hint_lbl.text = Loc.t("ЛКМ по карте · Space поворот", "LMB on map · Space to rotate") if is_bldgs else Loc.t("Спавн в центре экрана", "Spawn at screen center")
	if is_bldgs:
		for raw_k in keys:
			var bkey: String = str(raw_k)
			var bmeta := _find_building_meta_by_key(bkey)
			var bname: String = Loc.meta_name(bmeta)
			if bname.is_empty():
				bname = bkey
			var bicon: String = str(bmeta.get("icon_path", "icons/bldg_jp_tc.png"))
			var bhp: int = int(bmeta.get("hp", 500))
			var sub_txt: String = Loc.t("HP %d · Мгновенно", "HP %d · Instant") % bhp
			var accent := Color(0.20, 0.10, 0.13, 0.94) if bkey == "demon_barracks" else (Color(0.18, 0.15, 0.08, 0.94) if (bkey == "castle" or bkey == "hero_altar" or bkey == "town_center") else COL_LACQUER_CARD)
			var btn := _make_cmd_tile(bname, sub_txt, bicon, Vector2(226, 76), accent, false, false, COL_GOLD_BRIGHT if bkey == "castle" else COL_MUTED)
			btn.tooltip_text = Loc.t(
				"%s (%s)\n%s\nЛКМ — выбрать место на карте (Shift+ЛКМ — несколько подряд, Space — поворот)",
				"%s (%s)\n%s\nLMB — place on map (Shift+LMB — chain place, Space — rotate)"
			) % [bname, sub_txt, Loc.meta_desc(bmeta)]
			var cap_bkey: String = bkey
			var cap_rad: float = float(bmeta.get("radius", 2.4))
			var cap_name: String = bname
			btn.pressed.connect(func() -> void:
				_sandbox_start_place_building(cap_bkey, cap_rad, cap_name)
			)
			_sandbox_unit_grid.add_child(btn)
		return

	for raw_k in keys:
		var ukey: String = str(raw_k)
		var umeta := _find_unit_meta_by_key(ukey)
		var ukind: int = int(umeta.get("kind", umeta.get("index", -1)))
		var as_cmd: bool = _sandbox_as_commander and _is_commander_eligible_kind(ukind)
		var uname: String = Loc.meta_name(umeta)
		if uname.is_empty():
			uname = ukey
		var uicon: String = str(umeta.get("icon_path", "icons/unit_samurai.png"))
		var base_hp: int = int(umeta.get("hp", 0))
		var show_hp: int = int(round(float(base_hp) * 1.30)) if as_cmd else base_hp
		if as_cmd:
			uname = Loc.t("★ Генерал Даймё", "★ Daimyo General") if ukind == 8 else ("★ %s" % uname)
		var stat_sub: String = (Loc.t("HP %d · Командир", "HP %d · Commander") % show_hp) if as_cmd else (Loc.t("HP %d · АТК %.0f", "HP %d · ATK %.0f") % [show_hp, float(umeta.get("attack", 0))])
		var accent := Color(0.24, 0.165, 0.06, 0.96) if as_cmd else (Color(0.18, 0.09, 0.11, 0.94) if _sandbox_cat_idx == 3 else (Color(0.19, 0.14, 0.08, 0.94) if _sandbox_cat_idx == 2 else COL_LACQUER_CARD))
		var btn := _make_cmd_tile(uname, stat_sub, uicon, Vector2(226, 76), accent, false, as_cmd, COL_GOLD_BRIGHT if as_cmd else COL_MUTED)
		var sb_desc: String = Loc.meta_desc(umeta).strip_edges()
		var sb_strong_vs: String = _format_unit_strong_vs(umeta)
		var sb_tip: String = "%s\n%s" % [uname, stat_sub]
		if not sb_desc.is_empty():
			sb_tip += "\n" + sb_desc
		if not sb_strong_vs.is_empty():
			sb_tip += "\n" + sb_strong_vs
		btn.tooltip_text = sb_tip
		var cap_ukey: String = ukey
		btn.pressed.connect(func() -> void:
			_sandbox_spawn_unit(cap_ukey)
		)
		_sandbox_unit_grid.add_child(btn)


func _sandbox_start_place_building(bkey: String, radius: float, bname: String) -> void:
	if cam_input != null and cam_input.has_method("start_sandbox_build_mode"):
		cam_input.start_sandbox_build_mode(bkey, radius, _sandbox_team)
		var team_txt := "Союзник" if _sandbox_team == 0 else "Враг"
		push_toast("Песочница (%s): выберите место для «%s» · Shift — серия · Space — поворот" % [team_txt, bname], COL_GOLD_BRIGHT, 3.0)
	_play_click()


func _sandbox_spawn_unit(ukey: String) -> void:
	if world == null or world.sim_bridge == null or cam_input == null:
		return
	var fx: float = cam_input.target_focus.x
	var fz: float = cam_input.target_focus.z
	var umeta := _find_unit_meta_by_key(ukey)
	var ukind: int = int(umeta.get("kind", umeta.get("index", -1)))
	var spawn_cmd: bool = _sandbox_as_commander and _is_commander_eligible_kind(ukind) and world.sim_bridge.has_method("CmdSandboxSpawnCommander")
	var count: int = maxi(1, _sandbox_batch_count)
	if spawn_cmd:
		for _i in range(count):
			world.sim_bridge.CmdSandboxSpawnCommander(ukey, fx, fz, _sandbox_team)
	elif world.sim_bridge.has_method("CmdSandboxSpawnUnit"):
		for _i in range(count):
			world.sim_bridge.CmdSandboxSpawnUnit(ukey, fx, fz, _sandbox_team)
	_play_click()


func _sandbox_quick_resources() -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxAddResources", "CmdSandboxResources", "CmdAddResources"],
		[[5000], [5000, 5000, 5000, 5000], [world.local_team, 5000], []]
	)
	_ui_accum = 1.0


func _sandbox_quick_age4() -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxSetAge", "CmdSandboxAge", "CmdSetAge", "CmdSandboxMaxAge"],
		[[4], [world.local_team, 4], []]
	)
	_ui_accum = 1.0


func _sandbox_quick_spirit_max() -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxRefillSpirit", "CmdSandboxMaxSpirit", "CmdSandboxSetSpirit", "CmdSandboxFillSpirit"],
		[[], [150.0], [world.local_team, 150.0]]
	)
	_ui_accum = 1.0


func _sandbox_quick_karma(delta_val: float) -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxAdjustKarma", "CmdAdjustKarma", "CmdSandboxKarma"],
		[[delta_val], [world.local_team, delta_val]]
	)
	_ui_accum = 1.0


func _sandbox_quick_reset_karma() -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxResetKarma"],
		[[world.local_team], []]
	)
	_ui_accum = 1.0


func _sandbox_quick_reset_cooldowns() -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxResetCooldowns", "CmdSandboxRefillSpirit"],
		[[world.local_team], []]
	)
	_ui_accum = 1.0


func _sandbox_quick_delete_selected() -> void:
	if world == null or world.sim_bridge == null or world.selected_unit_ids.is_empty():
		return
	if world.sim_bridge.has_method("CmdSandboxDeleteSelected"):
		world.sim_bridge.CmdSandboxDeleteSelected(world.local_team, world.selected_unit_ids)
		world.set_selection(PackedInt32Array(), -1)
	_ui_accum = 1.0


func _sandbox_quick_toggle_ai(enabled: bool) -> void:
	if world == null or world.sim_bridge == null:
		return
	_call_sim_method_safe(
		["CmdSandboxSetAiEnabled", "CmdSandboxToggleAi", "CmdSetAiEnabled"],
		[[enabled], []]
	)


func _cache_sim_method_arities() -> void:
	_sim_method_arities.clear()
	if world == null or world.sim_bridge == null:
		return
	var mlist: Array = world.sim_bridge.get_method_list()
	for md in mlist:
		var mname: String = str(md.get("name", ""))
		if mname.begins_with("Cmd"):
			var args_arr: Array = md.get("args", [])
			var def_arr: Array = md.get("default_args", [])
			_sim_method_arities[mname] = {
				"max": args_arr.size(),
				"min": maxi(0, args_arr.size() - def_arr.size()),
			}


func _call_sim_method_safe(method_names: Array, arg_variants: Array) -> bool:
	if world == null or world.sim_bridge == null:
		return false
	for raw_name in method_names:
		var mname: String = str(raw_name)
		if not world.sim_bridge.has_method(mname):
			continue
		if _sim_method_arities.has(mname):
			var ar: Dictionary = _sim_method_arities[mname]
			var min_a: int = int(ar["min"])
			var max_a: int = int(ar["max"])
			for args in arg_variants:
				var a: Array = args
				if a.size() >= min_a and a.size() <= max_a:
					world.sim_bridge.callv(mname, a)
					return true
		elif not arg_variants.is_empty():
			world.sim_bridge.callv(mname, arg_variants[0])
			return true
	return false


# =============================================================================
# 7. Telemetry [F3], Mode & Quest Banners, Victory Overlay
# =============================================================================

func _build_telemetry_panel() -> void:
	_perf_panel = PanelContainer.new()
	_perf_panel.position = Vector2(12, 72)
	_perf_panel.visible = _perf_visible
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.048, 0.045, 0.052, 0.88), COL_GOLD_SOFT, 7, 1, 10, 6))
	_root.add_child(_perf_panel)

	_perf_lbl = Label.new()
	_perf_lbl.add_theme_font_size_override("font_size", 12)
	_perf_lbl.add_theme_color_override("font_color", COL_IVORY)
	_perf_panel.add_child(_perf_lbl)


func _build_mode_and_quest_banners() -> void:
	# Global Goddess Sunmo Ceasefire Top Banner (visible to ALL players while ceasefire is active!)
	_sunmo_peace_banner = PanelContainer.new()
	_sunmo_peace_banner.name = "SunmoCeasefireBanner"
	_sunmo_peace_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sunmo_peace_banner.offset_left = -350.0
	_sunmo_peace_banner.offset_right = 350.0
	_sunmo_peace_banner.offset_top = 56.0
	_sunmo_peace_banner.offset_bottom = 92.0
	_sunmo_peace_banner.visible = false
	_sunmo_peace_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sunmo_peace_banner.add_theme_stylebox_override(
		"panel",
		_make_lacquer_style(Color(0.972, 0.942, 0.858, 0.96), Color(0.92, 0.74, 0.28, 1.0), 9, 2, 18, 6)
	)
	_root.add_child(_sunmo_peace_banner)

	_sunmo_peace_lbl = Label.new()
	_sunmo_peace_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sunmo_peace_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sunmo_peace_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_display_label(_sunmo_peace_lbl, 15, Color(0.22, 0.14, 0.04, 1.0), false)
	_sunmo_peace_banner.add_child(_sunmo_peace_lbl)

	_mode_banner = PanelContainer.new()
	_mode_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mode_banner.offset_left = -290
	_mode_banner.offset_right = 290
	_mode_banner.offset_top = 72
	_mode_banner.offset_bottom = 108
	_mode_banner.visible = false
	_mode_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_banner.add_theme_stylebox_override("panel", _make_lacquer_style(COL_VERMILION_BG, COL_GOLD_BRIGHT, 7, 1, 14, 6))
	_root.add_child(_mode_banner)

	_mode_lbl = Label.new()
	_mode_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_mode_lbl, 14, COL_HEADING)
	_mode_banner.add_child(_mode_lbl)

	# Interactive Private Per-Team Ukiyo-e Lacquer & Washi Quest Scroll Card (strictly local_team only!)
	_quest_banner = PanelContainer.new()
	_quest_banner.name = "PrivateQuestScrollPanel"
	_quest_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_banner.offset_left = -392.0
	_quest_banner.offset_right = -12.0
	_quest_banner.offset_top = 74.0
	_quest_banner.custom_minimum_size = Vector2(380.0, 0.0)
	_quest_banner.visible = false
	_quest_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_quest_banner.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(16, 16, Color(1.0, 1.0, 1.0, 0.97)))
	_root.add_child(_quest_banner)

	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 8)
	qv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_banner.add_child(qv)

	# Scroll Header: Hanko Kanji Seal + Speaker + Bold Gold Quest Title
	var q_hdr := HBoxContainer.new()
	q_hdr.add_theme_constant_override("separation", 10)
	q_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qv.add_child(q_hdr)

	_quest_seal_frame = PanelContainer.new()
	_quest_seal_frame.custom_minimum_size = Vector2(38.0, 38.0)
	_quest_seal_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_quest_seal_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_seal_frame.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.32, 0.10, 0.09, 0.96), COL_GOLD_BRIGHT, 7, 2, 2, 2))
	q_hdr.add_child(_quest_seal_frame)

	_quest_seal_lbl = Label.new()
	_quest_seal_lbl.text = "報"
	_quest_seal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_seal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quest_seal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kf_q := JapaneseUiTheme.get_kanji_font()
	if kf_q != null:
		_quest_seal_lbl.add_theme_font_override("font", kf_q)
	_quest_seal_lbl.add_theme_font_size_override("font_size", 19)
	_quest_seal_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_quest_seal_frame.add_child(_quest_seal_lbl)

	var q_titles := VBoxContainer.new()
	q_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	q_titles.add_theme_constant_override("separation", 2)
	q_titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_hdr.add_child(q_titles)

	_quest_speaker_lbl = Label.new()
	_quest_speaker_lbl.text = ""
	_quest_speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_speaker_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_speaker_lbl.clip_text = false
	_quest_speaker_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_quest_speaker_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_quest_speaker_lbl, 11, Color(0.86, 0.78, 0.62, 0.95))
	q_titles.add_child(_quest_speaker_lbl)

	_quest_title_lbl = Label.new()
	_quest_title_lbl.text = ""
	_quest_title_lbl.custom_minimum_size = Vector2(240.0, 0.0)
	_quest_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_title_lbl.clip_text = false
	_quest_title_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_quest_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_display_label(_quest_title_lbl, 15, COL_GOLD_BRIGHT, false)
	_quest_title_lbl.add_theme_constant_override("line_spacing", -1)
	q_titles.add_child(_quest_title_lbl)

	qv.add_child(JapaneseUiTheme.make_brush_divider(6.0, Color(0.95, 0.82, 0.45, 0.72)))

	# Warm Sunlit Washi Parchment Story Well (dark sumi ink on #F5ECD8 cream — museum readability!)
	var washi_well := PanelContainer.new()
	washi_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	washi_well.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	washi_well.add_theme_stylebox_override(
		"panel",
		_make_lacquer_style(Color(0.964, 0.928, 0.852, 0.98), Color(0.72, 0.57, 0.31, 0.82), 6, 1, 11, 8)
	)
	qv.add_child(washi_well)

	_quest_body_lbl = Label.new()
	_quest_body_lbl.text = ""
	_quest_body_lbl.custom_minimum_size = Vector2(304.0, 0.0)
	_quest_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_body_lbl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_quest_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_body_lbl.clip_text = false
	_quest_body_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_quest_body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_sumi_label(_quest_body_lbl, 13, JapaneseUiTheme.COL_SUMI_INK, false)
	_quest_body_lbl.add_theme_constant_override("line_spacing", 2)
	washi_well.add_child(_quest_body_lbl)
	_quest_lbl = _quest_body_lbl

	# Primary Accept/Help Button (full width so Russian action text NEVER truncates!)
	_quest_accept_btn = _make_compact_btn("Принять", "", Vector2(0.0, 34.0), Color(0.11, 0.29, 0.21, 0.97), 13, false, false)
	_quest_accept_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_accept_btn.visible = false
	_quest_accept_btn.pressed.connect(_on_quest_accept_pressed)
	qv.add_child(_quest_accept_btn)

	# Secondary Action Row: [К месту] + [Закрыть / decline_label]
	var q_btn_row := HBoxContainer.new()
	q_btn_row.add_theme_constant_override("separation", 8)
	qv.add_child(q_btn_row)

	_quest_focus_btn = _make_compact_btn("К месту", "", Vector2(106.0, 32.0), Color(0.18, 0.14, 0.08, 0.96), 13, false, false)
	_quest_focus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_focus_btn.tooltip_text = "Перенести камеру к цели задания"
	_quest_focus_btn.visible = false
	_quest_focus_btn.pressed.connect(_on_quest_focus_pressed)
	q_btn_row.add_child(_quest_focus_btn)

	_quest_close_btn = _make_compact_btn("Закрыть", "", Vector2(106.0, 32.0), COL_VERMILION_BG, 13, false, false)
	_quest_close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_close_btn.tooltip_text = "Закрыть свиток (только для вашего клана)"
	_quest_close_btn.pressed.connect(_on_quest_close_pressed)
	q_btn_row.add_child(_quest_close_btn)

	# Top-Left Persistent Collapsible Quest Journal («Свиток заданий · 任務 (N)», Edo Urushi & Vermilion Hanko Seal!)
	_quest_tracker_panel = PanelContainer.new()
	_quest_tracker_panel.name = "TopLeftQuestJournal"
	_quest_tracker_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_quest_tracker_panel.offset_left = 12.0
	_quest_tracker_panel.offset_right = 296.0
	_quest_tracker_panel.offset_top = 66.0
	_quest_tracker_panel.custom_minimum_size = Vector2(284.0, 0.0)
	_quest_tracker_panel.clip_contents = true
	_quest_tracker_panel.visible = false
	_quest_tracker_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_quest_tracker_panel.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(10, 8, Color(1.0, 1.0, 1.0, 0.95)))
	_root.add_child(_quest_tracker_panel)

	var tr_v := VBoxContainer.new()
	tr_v.add_theme_constant_override("separation", 6)
	_quest_tracker_panel.add_child(tr_v)

	_quest_tracker_toggle_btn = Button.new()
	_quest_tracker_toggle_btn.text = ""
	_quest_tracker_toggle_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_quest_tracker_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_tracker_toggle_btn.clip_contents = true
	_apply_button_styles(_quest_tracker_toggle_btn, Color(0.145, 0.105, 0.072, 0.96), COL_GOLD_LINE, 5, 1, 6, 3)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hdr_hb.offset_left = 5.0
	hdr_hb.offset_right = -6.0
	hdr_hb.offset_top = 3.0
	hdr_hb.offset_bottom = -3.0
	hdr_hb.add_theme_constant_override("separation", 7)
	hdr_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_tracker_toggle_btn.add_child(hdr_hb)

	var hanko_box := PanelContainer.new()
	hanko_box.custom_minimum_size = Vector2(22.0, 22.0)
	hanko_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hanko_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hanko_box.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.62, 0.14, 0.11, 0.98), COL_GOLD_BRIGHT, 4, 1, 2, 0))
	hdr_hb.add_child(hanko_box)

	var hanko_lbl := Label.new()
	hanko_lbl.text = "任"
	hanko_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hanko_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hanko_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kf_qt := JapaneseUiTheme.get_kanji_font()
	if kf_qt != null:
		hanko_lbl.add_theme_font_override("font", kf_qt)
	hanko_lbl.add_theme_font_size_override("font_size", 12)
	hanko_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	hanko_box.add_child(hanko_lbl)

	_quest_tracker_hdr_lbl = Label.new()
	_quest_tracker_hdr_lbl.text = "Свиток заданий · 任務 (0) ▾"
	_quest_tracker_hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_tracker_hdr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quest_tracker_hdr_lbl.clip_text = true
	_quest_tracker_hdr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_quest_tracker_hdr_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_quest_tracker_hdr_lbl, 12, COL_GOLD_BRIGHT)
	hdr_hb.add_child(_quest_tracker_hdr_lbl)

	_bind_smart_tooltip(_quest_tracker_toggle_btn, {
		"title": "Свиток заданий",
		"kanji": "任務",
		"icon": "ic_scroll.png",
		"body": "Все поручения, предприятия, пострадавшие деревни и Священные Тории долины.\nНажмите на любое задание, чтобы прочитать свиток и найти цель на карте.",
	})
	_quest_tracker_toggle_btn.pressed.connect(func() -> void:
		_quest_tracker_expanded = not _quest_tracker_expanded
		if _quest_tracker_scroll != null:
			_quest_tracker_scroll.visible = _quest_tracker_expanded
		if not _quest_tracker_expanded:
			_close_quest_journal_detail()
		_quest_tracker_sig = ""
		if _quest_tracker_panel != null:
			_quest_tracker_panel.reset_size()
		_reposition_quest_tracker()
		_play_click()
	)
	tr_v.add_child(_quest_tracker_toggle_btn)

	_quest_tracker_scroll = ScrollContainer.new()
	_quest_tracker_scroll.name = "QuestJournalScroll"
	_quest_tracker_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_tracker_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_quest_tracker_scroll.visible = _quest_tracker_expanded
	_quest_tracker_scroll.set_meta("_max_scroll_h", 196.0)
	tr_v.add_child(_quest_tracker_scroll)

	_quest_tracker_list = VBoxContainer.new()
	_quest_tracker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_tracker_list.add_theme_constant_override("separation", 4)
	_quest_tracker_scroll.add_child(_quest_tracker_list)

	# Side-Attached Readable Quest Detail Scroll (opens right beside Top-Left Journal, never covers Karma Card!)
	_quest_detail_panel = PanelContainer.new()
	_quest_detail_panel.name = "QuestJournalDetailScroll"
	_quest_detail_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_quest_detail_panel.offset_left = 304.0
	_quest_detail_panel.offset_right = 636.0
	_quest_detail_panel.offset_top = 66.0
	_quest_detail_panel.custom_minimum_size = Vector2(332.0, 0.0)
	_quest_detail_panel.clip_contents = true
	_quest_detail_panel.visible = false
	_quest_detail_panel.z_index = 45
	_quest_detail_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_quest_detail_panel.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(13, 11, Color(1.0, 1.0, 1.0, 0.98)))
	_root.add_child(_quest_detail_panel)

	var qdv := VBoxContainer.new()
	qdv.add_theme_constant_override("separation", 7)
	qdv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_detail_panel.add_child(qdv)

	var qd_hdr := HBoxContainer.new()
	qd_hdr.add_theme_constant_override("separation", 9)
	qd_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qdv.add_child(qd_hdr)

	_quest_detail_seal_frame = PanelContainer.new()
	_quest_detail_seal_frame.custom_minimum_size = Vector2(34.0, 34.0)
	_quest_detail_seal_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_quest_detail_seal_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_detail_seal_frame.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.32, 0.10, 0.09, 0.96), COL_GOLD_BRIGHT, 7, 2, 2, 2))
	qd_hdr.add_child(_quest_detail_seal_frame)

	_quest_detail_seal_lbl = Label.new()
	_quest_detail_seal_lbl.text = "任"
	_quest_detail_seal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_detail_seal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quest_detail_seal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kf_qd := JapaneseUiTheme.get_kanji_font()
	if kf_qd != null:
		_quest_detail_seal_lbl.add_theme_font_override("font", kf_qd)
	_quest_detail_seal_lbl.add_theme_font_size_override("font_size", 17)
	_quest_detail_seal_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_quest_detail_seal_frame.add_child(_quest_detail_seal_lbl)

	var qd_titles := VBoxContainer.new()
	qd_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qd_titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	qd_titles.add_theme_constant_override("separation", 1)
	qd_titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qd_hdr.add_child(qd_titles)

	_quest_detail_speaker_lbl = Label.new()
	_quest_detail_speaker_lbl.text = ""
	_quest_detail_speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_speaker_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_detail_speaker_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_quest_detail_speaker_lbl, 11, Color(0.86, 0.78, 0.62, 0.95))
	qd_titles.add_child(_quest_detail_speaker_lbl)

	_quest_detail_title_lbl = Label.new()
	_quest_detail_title_lbl.text = ""
	_quest_detail_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_detail_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_display_label(_quest_detail_title_lbl, 14, COL_GOLD_BRIGHT, false)
	_quest_detail_title_lbl.add_theme_constant_override("line_spacing", -1)
	qd_titles.add_child(_quest_detail_title_lbl)

	var qd_x_btn := _make_compact_btn("✕", "", Vector2(28.0, 28.0), Color(0.24, 0.08, 0.08, 0.94), 12, false, false)
	qd_x_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_bind_smart_tooltip(qd_x_btn, { "title": "Закрыть описание задания" })
	qd_x_btn.pressed.connect(func() -> void:
		_close_quest_journal_detail()
		_play_click()
	)
	qd_hdr.add_child(qd_x_btn)

	qdv.add_child(JapaneseUiTheme.make_brush_divider(5.0, Color(0.95, 0.82, 0.45, 0.68)))

	var qd_washi := PanelContainer.new()
	qd_washi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qd_washi.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.964, 0.928, 0.852, 0.98), Color(0.72, 0.57, 0.31, 0.82), 6, 1, 10, 7))
	qdv.add_child(qd_washi)

	_quest_detail_body_lbl = Label.new()
	_quest_detail_body_lbl.text = ""
	_quest_detail_body_lbl.custom_minimum_size = Vector2(276.0, 0.0)
	_quest_detail_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_detail_body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_sumi_label(_quest_detail_body_lbl, 12, JapaneseUiTheme.COL_SUMI_INK, false)
	_quest_detail_body_lbl.add_theme_constant_override("line_spacing", 2)
	qd_washi.add_child(_quest_detail_body_lbl)

	var qd_prog_box := PanelContainer.new()
	qd_prog_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qd_prog_box.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.085, 0.078, 0.105, 0.95), COL_GOLD_SOFT, 6, 1, 9, 5))
	qdv.add_child(qd_prog_box)

	var qd_pv := VBoxContainer.new()
	qd_pv.add_theme_constant_override("separation", 3)
	qd_pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qd_prog_box.add_child(qd_pv)

	_quest_detail_progress_lbl = Label.new()
	_quest_detail_progress_lbl.text = ""
	_quest_detail_progress_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_progress_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_detail_progress_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_quest_detail_progress_lbl, 12, COL_GOLD_BRIGHT)
	qd_pv.add_child(_quest_detail_progress_lbl)

	_quest_detail_reward_lbl = Label.new()
	_quest_detail_reward_lbl.text = ""
	_quest_detail_reward_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_reward_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_detail_reward_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_quest_detail_reward_lbl, 11, Color(0.56, 0.94, 0.72))
	qd_pv.add_child(_quest_detail_reward_lbl)

	var qd_btns := HBoxContainer.new()
	qd_btns.add_theme_constant_override("separation", 7)
	qdv.add_child(qd_btns)

	_quest_detail_accept_btn = _make_compact_btn("Принять", "", Vector2(0.0, 31.0), Color(0.11, 0.30, 0.21, 0.97), 12, false, false)
	_quest_detail_accept_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_accept_btn.visible = false
	_quest_detail_accept_btn.pressed.connect(func() -> void:
		if _quest_detail_accept_qid >= 0:
			_cmd_accept_quest(_quest_detail_accept_qid)
			_play_click()
	)
	qd_btns.add_child(_quest_detail_accept_btn)

	_quest_detail_focus_btn = _make_compact_btn("Показать на карте", "", Vector2(0.0, 31.0), Color(0.19, 0.145, 0.075, 0.97), 12, false, false)
	_quest_detail_focus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_detail_focus_btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_quest_detail_focus_btn.pressed.connect(func() -> void:
		if _quest_detail_is_torii:
			_on_torii_pill_pressed()
		elif _quest_detail_has_pos and cam_input != null:
			cam_input.jump_to_world(_quest_detail_active_pos)
			add_minimap_ping(_quest_detail_active_pos, COL_GOLD_BRIGHT)
			_play_click()
	)
	qd_btns.add_child(_quest_detail_focus_btn)

	# Non-blocking Ukiyo-e Tactical Toast Ribbon (shows exact Sacred Torii income & alerts without clobbering Calligraphy Banner!)
	_sacred_toast_panel = PanelContainer.new()
	_sacred_toast_panel.name = "SacredRewardToast"
	_sacred_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sacred_toast_panel.offset_left = -310.0
	_sacred_toast_panel.offset_right = 310.0
	_sacred_toast_panel.offset_top = 74.0
	_sacred_toast_panel.offset_bottom = 110.0
	_sacred_toast_panel.visible = false
	_sacred_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sacred_toast_panel.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.085, 0.062, 0.092, 0.94), COL_GOLD_BRIGHT, 8, 2, 16, 6))
	_root.add_child(_sacred_toast_panel)

	_sacred_toast_lbl = Label.new()
	_sacred_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sacred_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sacred_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_sacred_toast_lbl, 14, COL_GOLD_BRIGHT, true)
	_sacred_toast_panel.add_child(_sacred_toast_lbl)


func _build_hover_tooltip() -> void:
	_hover_tooltip = PanelContainer.new()
	_hover_tooltip.name = "ContextualHoverTooltip"
	_hover_tooltip.visible = false
	_hover_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_tooltip.z_index = 40
	_hover_panel_sb = _make_lacquer_style(Color(0.058, 0.052, 0.072, 0.94), COL_GOLD_LINE, 7, 1, 10, 6)
	_hover_tooltip.add_theme_stylebox_override("panel", _hover_panel_sb)
	_root.add_child(_hover_tooltip)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_tooltip.add_child(vb)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(row1)

	_hover_dot = Panel.new()
	_hover_dot.custom_minimum_size = Vector2(8.0, 8.0)
	_hover_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hover_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_dot_sb = StyleBoxFlat.new()
	_hover_dot_sb.bg_color = COL_GOLD_BRIGHT
	_hover_dot_sb.set_corner_radius_all(4)
	_hover_dot.add_theme_stylebox_override("panel", _hover_dot_sb)
	row1.add_child(_hover_dot)

	_hover_title_lbl = Label.new()
	_hover_title_lbl.text = ""
	_hover_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_hover_title_lbl, 13, COL_HEADING)
	row1.add_child(_hover_title_lbl)

	_hover_sub_lbl = Label.new()
	_hover_sub_lbl.text = ""
	_hover_sub_lbl.visible = false
	_hover_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_hover_sub_lbl, 12, COL_GOLD_BRIGHT)
	vb.add_child(_hover_sub_lbl)

	_hover_action_lbl = Label.new()
	_hover_action_lbl.text = ""
	_hover_action_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_hover_action_lbl, 11, COL_IVORY)
	vb.add_child(_hover_action_lbl)


func _build_victory_overlay() -> void:
	_victory_overlay = Control.new()
	_victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.visible = false
	add_child(_victory_overlay)

	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.020, 0.030, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580.0, 290.0)
	card.add_theme_stylebox_override("panel", JapaneseUiTheme.make_washi_scroll(32, 26, Color.WHITE))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 16)
	vb.add_child(head)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(50.0, 50.0), -7.0))

	_victory_title = Label.new()
	_victory_title.set_meta("_loc_dynamic", true)
	_victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_title.add_theme_font_size_override("font_size", 30)
	_victory_title.add_theme_color_override("font_color", JapaneseUiTheme.COL_VERMILION)
	head.add_child(_victory_title)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(50.0, 50.0), 7.0))

	vb.add_child(JapaneseUiTheme.make_brush_divider(10.0, Color(0.76, 0.44, 0.18, 0.92)))

	_victory_subtitle = Label.new()
	_victory_subtitle.set_meta("_loc_dynamic", true)
	_victory_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_victory_subtitle.visible = false
	JapaneseUiTheme.style_sumi_label(_victory_subtitle, 16, JapaneseUiTheme.COL_AMBER_INK, true)
	vb.add_child(_victory_subtitle)

	_victory_stats = Label.new()
	_victory_stats.set_meta("_loc_dynamic", true)
	_victory_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_stats.add_theme_font_size_override("font_size", 15)
	_victory_stats.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_INK)
	vb.add_child(_victory_stats)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	vb.add_child(row)

	var rematch := _make_compact_btn("Реванш", "", Vector2(164, 44), Color(0.14, 0.32, 0.20, 0.96), 14, false, false)
	JapaneseUiTheme.apply_urushi_button(rematch, Color(0.86, 1.08, 0.92), 14, 6, false, true)
	rematch.pressed.connect(_on_restart_match)
	row.add_child(rematch)

	var back := _make_compact_btn("В Главное Меню", "", Vector2(182, 44), COL_VERMILION_BG, 14, false, false)
	JapaneseUiTheme.apply_hanko_button(back, 14, 6, Color.WHITE, true)
	back.pressed.connect(_on_return_to_menu)
	row.add_child(back)


# =============================================================================
# 8. Live HUD Refresh Loop
# =============================================================================

func _refresh_hud_live() -> void:
	var snap: Dictionary = world.latest_snapshot
	if snap.is_empty():
		return

	var is_paused_sim: bool = bool(snap.get("paused", false))
	if _btn_pause != null and not _paused_by_modal:
		var p_int: int = 1 if is_paused_sim else 0
		if p_int != _last_hud_paused_state:
			_last_hud_paused_state = p_int
			_btn_pause.text = Loc.t("Пуск", "Resume") if is_paused_sim else Loc.t("Пауза", "Pause")
			_apply_button_styles(_btn_pause, COL_LACQUER_CARD, COL_GOLD_SOFT, 6, 1, 8, 4, is_paused_sim)
	if _mp_pause_banner != null and _mp_pause_lbl != null:
		var show_mp_pause: bool = _is_net_in_game() and is_paused_sim
		if _mp_pause_banner.visible != show_mp_pause:
			_mp_pause_banner.visible = show_mp_pause
		if show_mp_pause:
			var mp_txt := Loc.t("ПАУЗА · Хост приостановил матч", "PAUSED · Host paused the match") if _is_net_client() else Loc.t("ПАУЗА · Вы приостановили матч", "PAUSED · You paused the match")
			if _mp_pause_lbl.text != mp_txt:
				_mp_pause_lbl.text = mp_txt

	var lp := world.get_local_player_dict()
	if not lp.is_empty():
		var s_wood := str(int(lp.get("wood", 0)))
		if _lbl_wood.text != s_wood: _lbl_wood.text = s_wood
		var s_food := str(int(lp.get("food", 0)))
		if _lbl_food.text != s_food: _lbl_food.text = s_food
		var s_gold := str(int(lp.get("gold", 0)))
		if _lbl_gold.text != s_gold: _lbl_gold.text = s_gold
		var s_stone := str(int(lp.get("stone", 0)))
		if _lbl_stone.text != s_stone: _lbl_stone.text = s_stone
		var s_pop := "%d/%d" % [int(lp.get("pop", 0)), int(lp.get("pop_cap", 0))]
		if _lbl_pop.text != s_pop: _lbl_pop.text = s_pop
		_refresh_top_demon_cap_pill(lp)
		var spirit_v: float = float(lp.get("spirit", 0.0))
		var max_spirit_v: float = maxf(1.0, float(lp.get("max_spirit", 150.0)))
		var s_spirit := "%d/%d" % [int(spirit_v), int(max_spirit_v)]
		if _lbl_spirit.text != s_spirit: _lbl_spirit.text = s_spirit

		var age: int = clampi(int(lp.get("age", 1)), 1, 4)
		if age != _last_hud_age_rendered:
			_last_hud_age_rendered = age
			var am: Dictionary = AGE_META[age]
			_lbl_era.text = "%s · %s %s" % [am["roman"], am["kanji"], Loc.meta_name(am)]
			var etex := _load_icon(str(am["icon"]))
			if etex != null:
				_era_icon.texture = etex

		# Kitsune <-> Oni mini card & full scroll modal
		_refresh_karma_modal_from_lp(lp)

		# Bottom-Right Celestial Brush Spirit bar & live cooldowns
		if _brush_spirit_lbl != null:
			_brush_spirit_lbl.text = "%d / %d" % [int(spirit_v), int(max_spirit_v)]
		if _brush_spirit_bar != null:
			_brush_spirit_bar.max_value = max_spirit_v
			_brush_spirit_bar.value = spirit_v

		var hud_st := _fetch_hud_state()
		var cds: Array[float] = [
			float(lp.get("bloom_cd", 0.0)),
			float(lp.get("thunder_cd", 0.0)),
			float(lp.get("gale_cd", 0.0)),
			float(lp.get("sunrise_cd", 0.0)),
		]
		var raw_cds: Variant = hud_st.get("brush_cooldowns", null)
		if (raw_cds is Array or raw_cds is PackedFloat32Array) and (not _is_net_client() or bool(hud_st.get("_from_net", false))):
			for ci in range(mini(4, raw_cds.size())):
				cds[ci] = float(raw_cds[ci])

		var default_cost_mult: float = 0.85 if str(lp.get("civ", "")).to_lower() == "uesugi" else 1.0
		var brush_cost_mult: float = clampf(float(hud_st.get("brush_cost_mult", lp.get("brush_cost_mult", default_cost_mult))), 0.25, 2.0)
		var costs := [40.0, 65.0, 50.0, 75.0]
		var max_cds := [40.0, 35.0, 30.0, 40.0]
		for bi in range(4):
			var bk := _brush_keys[bi]
			for bm in world.brush_meta:
				if str(bm.get("key", "")) == bk:
					costs[bi] = float(bm.get("spirit_cost", costs[bi]))
					max_cds[bi] = maxf(1.0, float(bm.get("cooldown", max_cds[bi])))
					break
			costs[bi] = round(costs[bi] * brush_cost_mult)

		var free_brush: bool = _is_training_mode()
		var armed_key: String = ""
		if cam_input != null and cam_input.input_mode == RtsCameraInput.InputMode.BRUSH:
			armed_key = str(cam_input.pending_brush_key)

		for i in range(mini(4, _brush_btns.size())):
			var cd_v: float = cds[i]
			var need_sp: bool = (not free_brush) and (spirit_v < costs[i])
			var is_dis := cd_v > 0.1 or need_sp
			var is_armed := (not armed_key.is_empty() and armed_key == _brush_keys[i])
			_brush_btns[i].disabled = is_dis
			if is_armed:
				_brush_btns[i].modulate = Color(1.18, 1.12, 0.92, 1.0)
			else:
				_brush_btns[i].modulate = Color(0.60, 0.58, 0.62, 0.72) if is_dis else Color.WHITE
			if i < _brush_sweep_controls.size() and is_instance_valid(_brush_sweep_controls[i]):
				var sw := _brush_sweep_controls[i]
				if sw.has_method("set_ratio"):
					sw.call("set_ratio", clampf(cd_v / max_cds[i], 0.0, 1.0) if cd_v > 0.05 else 0.0)
			if cd_v > 0.1:
				_brush_status_lbls[i].text = "%.0f сек" % cd_v
				_brush_status_lbls[i].add_theme_color_override("font_color", COL_GOLD_BRIGHT)
			elif need_sp:
				_brush_status_lbls[i].text = Loc.t("%.0f Духа", "%.0f Spirit") % costs[i]
				_brush_status_lbls[i].add_theme_color_override("font_color", Color(0.92, 0.48, 0.44))
			elif is_armed:
				_brush_status_lbls[i].text = Loc.t("Готова", "Ready")
				_brush_status_lbls[i].add_theme_color_override("font_color", COL_GOLD_BRIGHT)
			else:
				_brush_status_lbls[i].text = (Loc.t("Свободно", "Free") if free_brush else (Loc.t("%.0f Духа", "%.0f Spirit") % costs[i]))
				_brush_status_lbls[i].add_theme_color_override("font_color", COL_SPIRIT)

		# Top-Bar Sacred Torii Counter & 180s Ascension Countdown Pill
		_refresh_sacred_torii_pill(hud_st, snap)

		# Live Treasure Claimed Banner & Reward Toast Tracker
		_poll_treasure_claimed_transitions(snap)

		# Goddess Sunmo Ability Medallion [U] & Global Ceasefire Top Banner
		_refresh_sunmo_ui(lp, snap)

		# Live Diplomacy bar, Start Council & Modals (active in Diplomacy Mode)
		_refresh_diplomacy_live(hud_st, snap)

		# Victory / Defeat check (with Sacred Ascension & Allied Team Victory!)
		var winner: int = int(snap.get("winner", -1))
		if winner >= 0 and not _victory_overlay.visible:
			_victory_overlay.visible = true
			var w_mask: int = int(hud_st.get("winning_teams_mask", snap.get("winning_teams_mask", 0)))
			var won: bool = ((w_mask & (1 << world.local_team)) != 0) if w_mask != 0 else (winner == world.local_team)
			var v_reason: String = str(hud_st.get("victory_reason", "")).strip_edges().to_lower()
			if v_reason.is_empty():
				v_reason = str(snap.get("victory_reason", "")).strip_edges().to_lower()
			var is_sacred_win: bool = (v_reason == "sacred")
			_victory_title.text = Loc.t("ПОБЕДА КЛАНА · 勝利!", "CLAN VICTORY · 勝利!") if won else Loc.t("ПОРАЖЕНИЕ · 敗北", "DEFEAT · 敗北")
			_victory_title.add_theme_color_override("font_color", Color(0.68, 0.44, 0.08) if won else JapaneseUiTheme.COL_VERMILION)
			if _victory_subtitle != null:
				if is_sacred_win:
					_victory_subtitle.visible = true
					_victory_subtitle.text = Loc.t("Божественное Вознесение — все 3 Священных Тории под защитой Ками!", "Sacred Ascension — all 3 Sacred Torii protected by the Kami!")
				else:
					_victory_subtitle.visible = false
			_victory_stats.text = Loc.t("Повержено врагов: %d  |  Потери: %d  |  Время: %s", "Enemies slain: %d  |  Losses: %d  |  Time: %s") % [
				int(lp.get("kills", 0)), int(lp.get("losses", 0)), _lbl_timer.text
			]
			if _calligraphy_banner != null:
				var banner_sub: String = Loc.t("Божественное Вознесение · 3 Священных Тории", "Sacred Ascension · 3 Sacred Torii") if is_sacred_win else (Loc.t("Слава векам Сэнгоку", "Glory to the Sengoku Ages") if won else Loc.t("Клан пал в битве", "The clan fell in battle"))
				_calligraphy_banner.show_callout(
					"昇天" if (is_sacred_win and won) else ("勝利" if won else "敗北"),
					Loc.t("ПОБЕДА КЛАНА!", "CLAN VICTORY!") if won else Loc.t("ПОРАЖЕНИЕ", "DEFEAT"),
					banner_sub,
					COL_GOLD_BRIGHT if won else COL_ONI,
					2.4,
					true
				)

		# Dramatic Okami / Shogun 2 Calligraphic Event Banners (Match Start, Age Up, 4 Brushes, Karma Tiers!)
		_poll_calligraphy_banner_events(lp, age, cds)

	# Refresh Live Hero & Idle Villager Quick-Select Medallion Strip
	_refresh_hero_quick_strip()

	var elapsed: float = float(snap.get("elapsed", 0.0))
	var mins: int = int(elapsed) / 60
	var secs: int = int(elapsed) % 60
	_lbl_timer.text = "%02d:%02d" % [mins, secs]

	# Private Per-Team Interactive Quest Scroll & Collapsible Active Objectives Mini-Pill
	_refresh_quest_scroll_and_tracker(snap)

	# Live idle-dock macro counters & Clan Quick-Stats if visible
	if _cmd_signature == "empty":
		_update_idle_macro_counts()
	if _is_idle_clan_view:
		_refresh_idle_clan_quick_stats(lp, snap)

	# Live selection HP / hero mana & cooldowns / queue / stance highlight
	_refresh_selection_and_commands(false)

	# Telemetry [F3] with EMA-smoothed FPS
	if _perf_visible and _perf_panel.visible:
		var vp := get_viewport()
		var vp_rid := vp.get_viewport_rid()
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
			_ema_fps, gpu_ms, cpu_ms, sim_ms, dc, prims, vram,
			int(snap.get("unit_count", 0)), int(snap.get("building_count", 0)), int(snap.get("resource_count", 0)),
			int(vp_sz.x), int(vp_sz.y), pname
		]


# =============================================================================
# 9. Selection Info Card & Categorized Command Matrix
# =============================================================================

func _on_selection_changed(_u: PackedInt32Array, _b: int) -> void:
	_mixed_show_orders = false
	_cancel_hud_target_mode()
	_refresh_selection_and_commands(true)


func _set_hp_bar_live(hp: float, max_hp: float) -> void:
	var mh: float = maxf(1.0, max_hp)
	var ratio: float = clampf(hp / mh, 0.0, 1.0)
	_sel_hp_wrap.visible = true
	_sel_hp_bar.max_value = mh
	_sel_hp_bar.value = clampf(hp, 0.0, mh)
	_sel_hp_text.text = "%d / %d HP" % [int(ceil(hp)), int(round(mh))]
	if _sel_hp_fill_sb != null:
		if ratio > 0.55:
			_sel_hp_fill_sb.bg_color = Color(0.20, 0.72, 0.36, 0.96)
		elif ratio > 0.28:
			_sel_hp_fill_sb.bg_color = Color(0.86, 0.64, 0.18, 0.96)
		else:
			_sel_hp_fill_sb.bg_color = Color(0.84, 0.22, 0.20, 0.96)


func _set_stat_pills(items: Array) -> void:
	for c in _sel_pills_row.get_children():
		c.queue_free()
	_sel_pills_row.visible = not items.is_empty()
	for it in items:
		var d: Dictionary = it
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.055, 0.050, 0.062, 0.96), COL_GOLD_LINE, 5, 1, 6, 3))

		var icon_name: String = str(d.get("icon", ""))
		var val_txt: String = str(d.get("v", ""))
		var key_txt: String = str(d.get("k", ""))
		var col: Color = d.get("col", COL_IVORY) as Color

		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 4)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(hb)

		if not icon_name.is_empty():
			var tex: Texture2D = _load_ui_glyph(icon_name)
			if tex == null:
				tex = _load_icon(icon_name)
			if tex != null:
				var tr := TextureRect.new()
				tr.texture = tex
				tr.custom_minimum_size = Vector2(16.0, 16.0)
				tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hb.add_child(tr)

		var l := Label.new()
		if not icon_name.is_empty() or key_txt.is_empty():
			l.text = val_txt
		else:
			l.text = "%s %s" % [key_txt, val_txt]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		JapaneseUiTheme.style_ui_bold_label(l, 12 if not icon_name.is_empty() else 11, col, true)
		hb.add_child(l)

		var tip_title: String = str(d.get("tip_title", ""))
		var tip_body: String = str(d.get("tip_body", ""))
		if not tip_title.is_empty() or not tip_body.is_empty():
			var payload: Dictionary = {
				"title": tip_title if not tip_title.is_empty() else key_txt,
				"body": tip_body,
			}
			var tip_kanji: String = str(d.get("tip_kanji", ""))
			if not tip_kanji.is_empty():
				payload["kanji"] = tip_kanji
			if not icon_name.is_empty():
				payload["icon"] = icon_name
			_bind_smart_tooltip(p, payload)

		_sel_pills_row.add_child(p)


func _refresh_selection_and_commands(force_rebuild_cmds: bool) -> void:
	var uids := world.selected_unit_ids
	var bid := world.selected_building_id
	var lp := world.get_local_player_dict()
	var cur_age: int = int(lp.get("age", 1))
	var alignment: float = float(lp.get("alignment", 0.0))
	var oni_unlocked: int = 1 if (-alignment) >= 200.0 or _is_training_mode() else 0
	var sunmo_flag: int = 1 if bool(lp.get("sunmo_unlocked", false)) or _is_training_mode() else 0
	_active_hero_id = -1

	# --- Case 1: Single Unit Selected ---
	if uids.size() == 1:
		var uid: int = uids[0]
		var rec := world.get_unit_record(uid)
		if not rec.is_empty():
			var kind: int = int(rec.get("kind", 0))
			var team: int = int(rec.get("team", -1))
			var meta: Dictionary = world.units_meta[kind] if kind >= 0 and kind < world.units_meta.size() else {}

			var ptex := _load_icon(str(meta.get("icon_path", "icons/unit_samurai.png")))
			if ptex != null:
				_sel_portrait.texture = ptex
			var is_cmd: bool = (int(rec.get("flags", 0)) & (1 << 19)) != 0
			var base_name: String = Loc.meta_name(meta)
			if base_name.is_empty():
				base_name = Loc.t("Воин", "Warrior")
			if is_cmd:
				_sel_name_lbl.text = Loc.t("Генерал Даймё", "Daimyo General") if kind == 8 else (Loc.t("Командир · %s", "Commander · %s") % base_name)
			else:
				_sel_name_lbl.text = base_name
			if is_cmd and kind == 8 and team == world.local_team:
				_sel_role_lbl.text = Loc.t("Генерал · Аура Бусидо (+20% АТК, +10% скр., +1 броня)", "General · Bushido Aura (+20% ATK, +10% Spd, +1 Armor)")
			elif is_cmd and team == world.local_team:
				_sel_role_lbl.text = Loc.t("Командир отряда · Аура (+15% АТК, +10% скр., +1 броня)", "Squad Commander · Aura (+15% ATK, +10% Spd, +1 Armor)")
			else:
				_sel_role_lbl.text = _get_unit_role_badge(kind, meta, team)
			_set_hp_bar_live(float(rec.get("hp", 0.0)), float(rec.get("max_hp", 1.0)))

			var is_ally: bool = (team == world.local_team)
			var is_altar_hero: bool = is_ally and (kind in [15, 16, 17, 30, 31] or bool(meta.get("is_hero", false)))
			_sel_mana_wrap.visible = is_altar_hero
			if is_altar_hero:
				_active_hero_id = uid

			var base_atk_v: float = float(meta.get("attack", 0.0))
			var eff_atk_v: float = float(rec.get("effective_attack", -1.0))
			if eff_atk_v < 0.0:
				eff_atk_v = base_atk_v
			var atk_delta: float = eff_atk_v - base_atk_v
			var atk_col: Color = Color(0.56, 1.0, 0.62) if atk_delta > 0.5 else (Color(1.0, 0.45, 0.42) if atk_delta < -0.5 else Color(0.98, 0.74, 0.44))
			var atk_tip_body: String = (Loc.t("Итоговый урон за удар: %.0f\nБазовый: %.0f · Модификатор: %+.0f (ауры, технологии, эффекты)", "Final damage per hit: %.0f\nBase: %.0f · Modifier: %+.0f (auras, techs, effects)") % [eff_atk_v, base_atk_v, atk_delta]) if absf(atk_delta) >= 0.5 else (Loc.t("Урон за один удар: %.0f.", "Damage per strike: %.0f.") % eff_atk_v)
			var ma_v: float = float(meta.get("melee_armor", 0.0))
			var pa_v: float = float(meta.get("pierce_armor", 0.0))
			var rng_v: float = float(meta.get("range", 1.0))
			var spd_v: float = float(meta.get("move_speed", 4.0))
			var upills_sig: String = "u_%d_%d_%d_%.0f_%.0f_%.0f_%.1f_%.1f_%s" % [uid, kind, 1 if is_cmd else 0, eff_atk_v, ma_v, pa_v, rng_v, spd_v, Loc.lang()]
			if force_rebuild_cmds or _last_pills_sig != upills_sig:
				_last_pills_sig = upills_sig
				var is_ram_cart: bool = (kind == 32)
				var dmg_pill_val: String = "265/680" if is_ram_cart else ("%.0f" % eff_atk_v)
				var dmg_pill_title: String = Loc.t("Подрыв · Войска / Здания", "Blast · Troops / Buildings") if is_ram_cart else Loc.t("Атака · Урон за удар", "Attack · Damage per Hit")
				var dmg_pill_kanji: String = "爆" if is_ram_cart else "攻"
				var dmg_pill_body: String = Loc.t("Взрыв скрытого динамита: 265 ед. по войскам и 680 ед. по зданиям по площади.", "Hidden dynamite blast: 265 AoE damage to troops and 680 AoE damage to buildings.") if is_ram_cart else atk_tip_body
				_set_stat_pills([
					{
						"icon": "ic_dmg.png",
						"v": dmg_pill_val,
						"col": COL_VERMILION if is_ram_cart else atk_col,
						"tip_title": dmg_pill_title,
						"tip_kanji": dmg_pill_kanji,
						"tip_body": dmg_pill_body,
					},
					{
						"icon": "ic_armor.png",
						"v": "%.0f/%.0f" % [ma_v, pa_v],
						"col": Color(0.75, 0.85, 0.96),
						"tip_title": Loc.t("Броня · Ближний бой / Стрелы", "Armor · Melee / Pierce"),
						"tip_kanji": "防",
						"tip_body": Loc.t("Защита от ближнего боя: %.0f\nЗащита от стрел и выстрелов: %.0f", "Melee Armor: %.0f\nPierce / Ranged Armor: %.0f") % [ma_v, pa_v],
					},
					{
						"icon": "ic_range.png",
						"v": "%.1f" % rng_v,
						"col": Color(0.84, 0.90, 0.72),
						"tip_title": Loc.t("Дальность атаки", "Attack Range"),
						"tip_kanji": "射",
						"tip_body": Loc.t("Дистанция поражения цели: %.1f м.", "Attack reach: %.1f m.") % rng_v,
					},
					{
						"icon": "ic_speed.png",
						"v": "%.1f" % spd_v,
						"col": COL_SPIRIT,
						"tip_title": Loc.t("Скорость передвижения", "Movement Speed"),
						"tip_kanji": "速",
						"tip_body": Loc.t("Скорость движения по полю боя: %.1f м/с.", "Battlefield speed: %.1f m/s.") % spd_v,
					},
				])

			_set_idle_clan_mode(false)
			_sel_queue_box.visible = false
			_sel_multi_box.visible = false
			_sel_desc_scroll.visible = true
			var desc: String = Loc.meta_desc(meta).strip_edges()
			if desc.is_empty():
				desc = Loc.t("Воин эпохи Сэнгоку, верный знамени своего клана.", "Sengoku era warrior loyal to their clan banner.")
			var strong_vs: String = _format_unit_strong_vs(meta)
			_sel_desc_lbl.text = (strong_vs + "\n" + desc) if not strong_vs.is_empty() else desc

			var sig: String
			if not is_ally:
				if team in [5, 7, 8] or kind in [24, 25, 27, 29]:
					sig = "neutral_npc_%d_%d" % [kind, team]
				else:
					sig = "enemy_unit_%d" % kind
			elif kind == 0:
				sig = "vill_cat%d_a%d_o%d" % [_build_cat_idx, cur_age, oni_unlocked]
			elif is_altar_hero:
				sig = "hero_%d_%d_s%d_m0" % [uid, kind, sunmo_flag]
			else:
				var has_st: int = 1 if kind in [5, 13] else 0
				var has_det: int = 1 if kind == 32 else 0
				sig = "mil_st%d_det%d_sm%d_m0" % [has_st, has_det, sunmo_flag]

			_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, rec)

			if is_altar_hero:
				_update_hero_skill_bar_live(uid, meta)
			if is_ally and kind != 0:
				_update_stance_formation_highlights(uid, rec)
			return

	# --- Case 2: Multiple Units Selected ---
	elif uids.size() > 1:
		_set_idle_clan_mode(false)
		var lead_uid: int = uids[0]
		var lead_rec := world.get_unit_record(lead_uid)
		var lead_kind: int = int(lead_rec.get("kind", 0))
		var lead_meta: Dictionary = world.units_meta[lead_kind] if lead_kind >= 0 and lead_kind < world.units_meta.size() else {}
		var ptex := _load_icon(str(lead_meta.get("icon_path", "icons/unit_samurai.png")))
		if ptex != null:
			_sel_portrait.texture = ptex
		_sel_name_lbl.text = Loc.t("Отряд: %d воинов", "Squad: %d warriors") % uids.size()
		_sel_role_lbl.text = Loc.t("Клик по портрету — выделить бойца", "Click portrait to select warrior")
		_sel_hp_wrap.visible = false
		_sel_mana_wrap.visible = false
		_sel_pills_row.visible = false
		_sel_queue_box.visible = false
		_sel_desc_scroll.visible = false
		_sel_multi_box.visible = true

		var has_villager: bool = false
		var has_military: bool = false
		var has_stealth: bool = false
		var has_detonate: bool = false
		var counts_by_name: Dictionary = {}
		var multi_sig_parts: PackedStringArray = PackedStringArray()
		for uid in uids:
			var rec := world.get_unit_record(uid)
			if rec.is_empty():
				continue
			var k: int = int(rec.get("kind", 0))
			if k == 0:
				has_villager = true
			else:
				has_military = true
			if k in [5, 13]:
				has_stealth = true
			if k == 32:
				has_detonate = true
			var m: Dictionary = world.units_meta[k] if k >= 0 and k < world.units_meta.size() else {}
			var nm: String = Loc.meta_name(m)
			if nm.is_empty():
				nm = Loc.t("Воин", "Warrior")
			counts_by_name[nm] = int(counts_by_name.get(nm, 0)) + 1
			multi_sig_parts.append(str(uid))

		var sum_parts: PackedStringArray = PackedStringArray()
		for nm in counts_by_name.keys():
			sum_parts.append("%s ×%d" % [str(nm), int(counts_by_name[nm])])
		_sel_multi_summary.text = " · ".join(sum_parts)

		var msig: String = ",".join(multi_sig_parts)
		if force_rebuild_cmds or msig != _sel_multi_sig:
			_sel_multi_sig = msig
			for c in _sel_multi_grid.get_children():
				c.queue_free()
			for i in range(mini(uids.size(), 15)):
				var uid: int = uids[i]
				var rec := world.get_unit_record(uid)
				var k: int = int(rec.get("kind", 0))
				var meta: Dictionary = world.units_meta[k] if k >= 0 and k < world.units_meta.size() else {}
				var hp_r: float = clampf(float(rec.get("hp", 1.0)) / maxf(1.0, float(rec.get("max_hp", 1.0))), 0.0, 1.0)
				var b := _make_multi_unit_badge(uid, meta, hp_r)
				_sel_multi_grid.add_child(b)

		var sig: String
		if has_villager and not _mixed_show_orders:
			sig = "mvill_%d_cat%d_a%d_o%d" % [1 if has_military else 0, _build_cat_idx, cur_age, oni_unlocked]
		else:
			sig = "mmil_v%d_st%d_det%d_sm%d_m1" % [1 if has_villager else 0, 1 if has_stealth else 0, 1 if has_detonate else 0, sunmo_flag]

		_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, lead_rec)
		if not has_villager or _mixed_show_orders:
			_update_stance_formation_highlights(lead_uid, lead_rec)
		return

	# --- Case 3: Building Selected (including Neutral Peaceful Enterprises!) ---
	elif bid >= 0:
		var rec := world.get_building_record(bid)
		if not rec.is_empty():
			var ent := _get_enterprise_for_building_safe(bid)
			if not ent.is_empty():
				_populate_enterprise_inspector_and_deck(bid, rec, ent, lp, force_rebuild_cmds)
				return

			var bkind: int = int(rec.get("kind", 0))
			var team: int = int(rec.get("team", -1))
			var bmeta: Dictionary = world.buildings_meta[bkind] if bkind >= 0 and bkind < world.buildings_meta.size() else {}
			var ptex := _load_icon(str(bmeta.get("icon_path", "icons/bldg_jp_tc.png")))
			if ptex != null:
				_sel_portrait.texture = ptex
			_sel_name_lbl.text = Loc.meta_name(bmeta)
			if _sel_name_lbl.text.is_empty():
				_sel_name_lbl.text = Loc.t("Постройка", "Building")
			_sel_role_lbl.text = _get_building_role_badge(bmeta, rec)
			_set_hp_bar_live(float(rec.get("hp", 0.0)), float(rec.get("max_hp", 1.0)))
			_sel_mana_wrap.visible = false

			var qinfo: Dictionary = world.sim_bridge.GetBuildingFrontQueue(bid) if (world.sim_bridge != null and not _is_net_client()) else {}
			var gar: int = int(qinfo.get("garrison_count", 0))
			var pop_prov: int = int(bmeta.get("pop_provide", 0))
			var bkey: String = str(bmeta.get("key", "")).to_lower()
			var is_farm: bool = (bkey == "farm") or bool(bmeta.get("is_farm", false))
			var farm_rem: int = -1
			var farm_max: int = 300
			if is_farm:
				var f_default: float = float(bmeta.get("farm_food_amount", 300.0))
				if f_default <= 0.0:
					f_default = 300.0
				var rem_f: float = float(qinfo.get("food_remaining", rec.get("food_remaining", rec.get("farm_food", -1.0))))
				var max_f: float = float(qinfo.get("max_food", rec.get("max_food", -1.0)))
				# Look up authoritative live bldg_food_remaining & bldg_max_food arrays (handles Peasant 500 & Era IV 925!)
				var b_ids: PackedInt32Array = world.latest_snapshot.get("bldg_ids", PackedInt32Array())
				var b_foods: Variant = world.latest_snapshot.get("bldg_food_remaining", null)
				var b_mfoods: Variant = world.latest_snapshot.get("bldg_max_food", null)
				var has_food_arr: bool = b_foods is PackedFloat32Array or b_foods is Array
				var has_mfood_arr: bool = b_mfoods is PackedFloat32Array or b_mfoods is Array
				if has_food_arr or has_mfood_arr:
					for bi_idx in range(b_ids.size()):
						if b_ids[bi_idx] == bid:
							if rem_f < 0.0 and has_food_arr and bi_idx < b_foods.size():
								rem_f = float(b_foods[bi_idx])
							if has_mfood_arr and bi_idx < b_mfoods.size():
								var snap_mf: float = float(b_mfoods[bi_idx])
								if snap_mf > 0.0:
									max_f = snap_mf
							break
				if rem_f < 0.0:
					rem_f = f_default
				if max_f <= 0.0:
					max_f = f_default
				farm_max = maxi(1, int(round(maxf(max_f, rem_f))))
				farm_rem = maxi(0, int(round(rem_f)))

			var pills: Array = []
			if is_farm and farm_rem >= 0:
				var f_ratio: float = float(farm_rem) / float(farm_max)
				var f_col: Color = Color(0.98, 0.84, 0.42) if f_ratio > 0.35 else (Color(0.98, 0.62, 0.26) if f_ratio > 0.15 else Color(0.96, 0.38, 0.34))
				pills.append({
					"icon": "ic_food.png",
					"v": "%d/%d" % [farm_rem, farm_max],
					"col": f_col,
					"tip_title": "Запас риса на поле",
					"tip_kanji": "米",
					"tip_body": "Оставшийся урожай риса: %d из %d." % [farm_rem, farm_max],
				})
			else:
				pills.append({
					"icon": "ic_armor.png",
					"v": str(gar),
					"col": Color(0.76, 0.88, 0.98),
					"tip_title": "Гарнизон постройки",
					"tip_kanji": "守",
					"tip_body": "Укрытые внутри бойцы и крестьяне: %d." % gar,
				})
			if pop_prov > 0:
				pills.append({
					"icon": "ic_hp.png",
					"v": "+%d" % pop_prov,
					"col": Color(0.72, 0.94, 0.62),
					"tip_title": "Прирост населения",
					"tip_kanji": "民",
					"tip_body": "Эта постройка увеличивает лимит населения клана на +%d." % pop_prov,
				})
			var b_age: int = clampi(int(bmeta.get("age_req", 1)), 1, 4)
			pills.append({
				"icon": "ic_scroll.png",
				"v": str(AGE_META[b_age]["roman"]),
				"col": COL_GOLD_BRIGHT,
				"tip_title": Loc.t("Эпоха постройки", "Building Era"),
				"tip_kanji": "代",
				"tip_body": Loc.t("Доступна начиная с Эпохи %s (%s).", "Available starting in Era %s (%s).") % [str(AGE_META[b_age]["roman"]), Loc.meta_name(AGE_META[b_age])],
			})
			var bpills_sig: String = "b_%d_%d_%d_%d_%d_%s" % [bid, gar, pop_prov, farm_rem, farm_max, Loc.lang()]
			if force_rebuild_cmds or _last_pills_sig != bpills_sig:
				_last_pills_sig = bpills_sig
				_set_stat_pills(pills)

			var qcount: int = int(qinfo.get("queue_count", 0))
			if qcount > 0:
				_sel_queue_box.visible = true
				_sel_queue_lbl.text = Loc.t("В очереди: %d", "Queued: %d") % qcount
				_sel_queue_bar.max_value = maxf(0.1, float(qinfo.get("total", 1.0)))
				_sel_queue_bar.value = float(qinfo.get("progress", 0.0))
			elif is_farm and farm_rem >= 0 and (int(rec.get("flags", 0)) & 1) != 0:
				_sel_queue_box.visible = true
				_sel_queue_lbl.text = Loc.t("Запас риса: %d / %d", "Rice Stock: %d / %d") % [farm_rem, farm_max]
				_sel_queue_bar.max_value = float(farm_max)
				_sel_queue_bar.value = float(farm_rem)
			else:
				_sel_queue_box.visible = false

			_set_idle_clan_mode(false)
			_sel_multi_box.visible = false
			_sel_desc_scroll.visible = true
			var bdesc: String = Loc.meta_desc(bmeta).strip_edges()
			_sel_desc_lbl.text = bdesc if not bdesc.is_empty() else Loc.t("Укрепление и хозяйственная постройка клана Сэнгоку.", "Sengoku clan stronghold and civic building.")

			var gate_locked: int = 1 if (int(rec.get("flags", 0)) & 4) != 0 else 0
			var gar_cnt_sig: int = int(qinfo.get("garrison_count", 0))
			var bell_sig: int = 1 if bool(qinfo.get("town_bell_active", false)) else 0
			var oni500_sig: int = 1 if (bkind == 17 and (maxf(0.0, -float(lp.get("alignment", 0.0))) > 500.0 or int(lp.get("demon_cap", 0)) >= 20)) else 0
			var hc_sig: int = _count_local_heroes_total() if bkind == 16 else 0
			var sig: String = "bldg_%d_%d_t%d_a%d_gl%d_g%d_tb%d_o5_%d_hc%d" % [bid, bkind, team, cur_age, gate_locked, gar_cnt_sig, bell_sig, oni500_sig, hc_sig]
			_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, rec)
			if bkind == 11 and team == world.local_team:
				_update_market_ui_live(lp)
			if team == world.local_team and _btn_commander != null and is_instance_valid(_btn_commander):
				_update_commander_building_btn_live(lp)
			return

	# --- Case 4: Universal Object Inspector (Trees, Gold, Stone, Berry, Wolves/Animals, Treasures, Sacred Torii) ---
	var sel_etype: String = _get_selected_entity_type()
	var sel_eid: int = _get_selected_entity_id()
	if not sel_etype.is_empty() and sel_eid >= 0:
		var info := _get_entity_inspect_info_safe(sel_etype, sel_eid)
		if not info.is_empty():
			_populate_universal_object_inspector(sel_etype, sel_eid, info, lp, force_rebuild_cmds)
			return

	# --- Case 5: Idle (No Selection — Interactive Clan Mon + Quick-Stats & Collapsible Scroll Dossier!) ---
	var civ_key: String = str(lp.get("civ", "oda"))
	var cmeta := _find_civ_meta_by_key(civ_key)
	var ctex := _load_icon(str(cmeta.get("banner_icon", "icons/civ_oda.png")))
	if ctex != null:
		_sel_portrait.texture = ctex
	var cname: String = Loc.meta_name(cmeta)
	if cname.is_empty():
		cname = Loc.t("Клан Сэнгоку", "Sengoku Clan")
	var ckanji: String = str(cmeta.get("kanji", "戦国"))
	_sel_name_lbl.text = "%s · %s" % [cname, ckanji]
	_sel_role_lbl.text = Loc.translate_text(str(cmeta.get("subtitle", "Ками но Куни")))
	_sel_hp_wrap.visible = false
	_sel_mana_wrap.visible = false
	_sel_pills_row.visible = false
	_sel_queue_box.visible = false
	_sel_multi_box.visible = false
	_sel_desc_scroll.visible = false
	_set_idle_clan_mode(true)
	_refresh_idle_clan_quick_stats(lp, world.latest_snapshot)
	_rebuild_command_deck_if_needed("empty", force_rebuild_cmds, lp, {})


func _make_multi_unit_badge(uid: int, meta: Dictionary, hp_ratio: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(54.0, 54.0)
	b.tooltip_text = Loc.t("%s · %d%% HP\nКлик — выбрать бойца", "%s · %d%% HP\nClick — select warrior") % [Loc.meta_name(meta) if not Loc.meta_name(meta).is_empty() else Loc.t("Воин", "Warrior"), int(round(hp_ratio * 100.0))]
	_apply_button_styles(b, COL_LACQUER_DEEP, COL_GOLD_LINE, 6, 1, 2, 2)

	var pbox := _make_ink_icon_badge(str(meta.get("icon_path", "icons/unit_samurai.png")), 42.0, 38.0, COL_GOLD_SOFT, false, false)
	var pframe := pbox["frame"] as PanelContainer
	pframe.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pframe.offset_left = -21
	pframe.offset_right = 21
	pframe.offset_top = 3
	pframe.offset_bottom = 45
	b.add_child(pframe)

	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.05, 0.05, 0.07, 0.95)
	bar_bg.anchor_left = 0.0
	bar_bg.anchor_right = 1.0
	bar_bg.anchor_top = 1.0
	bar_bg.anchor_bottom = 1.0
	bar_bg.offset_left = 3
	bar_bg.offset_right = -3
	bar_bg.offset_top = -6
	bar_bg.offset_bottom = -2
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bar_bg)

	var bar_fl := ColorRect.new()
	bar_fl.color = Color(0.24, 0.84, 0.42) if hp_ratio > 0.5 else (Color(0.92, 0.70, 0.22) if hp_ratio > 0.25 else Color(0.90, 0.24, 0.22))
	bar_fl.anchor_left = 0.0
	bar_fl.anchor_right = clampf(hp_ratio, 0.05, 1.0)
	bar_fl.anchor_top = 0.0
	bar_fl.anchor_bottom = 1.0
	bar_fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(bar_fl)

	var cap_uid: int = uid
	b.pressed.connect(func() -> void:
		world.set_selection(PackedInt32Array([cap_uid]), -1)
		_play_click()
	)
	return b


# =============================================================================
# 10. Command Matrix Builders (Idle Macro, Villager Build, Hero/Combat, Building)
# =============================================================================

func _rebuild_command_deck_if_needed(sig: String, force: bool, lp: Dictionary, rec: Dictionary) -> void:
	if sig == _cmd_signature and not force:
		return
	_cmd_signature = sig

	for c in _cmd_host.get_children():
		c.queue_free()
	_cmd_host.add_theme_constant_override("separation", 6)
	_hero_skill_btns.clear()
	_hero_skill_title_lbls.clear()
	_hero_skill_cd_lbls.clear()
	_hero_skill_icon_rects.clear()
	_hero_skill_sweeps.clear()
	_stance_btns.clear()
	_formation_btns.clear()
	_btn_stance_aggressive = null
	_btn_stance_defensive = null
	_btn_stance_stand = null
	_btn_form_line = null
	_btn_form_box = null
	_btn_form_scatter = null
	_btn_stealth = null
	_btn_sunmo = null
	_btn_commander = null
	_idle_vill_sub_lbl = null
	_army_sub_lbl = null
	_market_fee_banner = null
	_market_fee_lbl = null
	_market_buy_sub_lbls.clear()
	_market_sell_sub_lbls.clear()
	_market_buy_btns.clear()
	_market_sell_btns.clear()
	_active_train_keys.clear()
	_active_train_bid = -1

	if sig.begins_with("vill_") or sig.begins_with("mvill_"):
		var has_mil: bool = sig.begins_with("mvill_1_")
		_build_cmd_construction_deck(lp, has_mil)
	elif sig.begins_with("hero_"):
		_build_cmd_military_deck(lp, true, false, false, false)
	elif sig.begins_with("mil_") or sig.begins_with("mmil_"):
		var has_st: bool = sig.contains("_st1_")
		var has_det: bool = sig.contains("_det1_")
		var has_vill_back: bool = sig.begins_with("mmil_v1_")
		var is_multi: bool = sig.ends_with("_m1")
		_build_cmd_military_deck(lp, false, has_st, has_vill_back, is_multi, has_det)
	elif sig.begins_with("bldg_"):
		_build_cmd_building_deck(lp, rec)
	elif sig.begins_with("enterprise_"):
		_build_cmd_enterprise_deck(lp, rec)
	elif sig.begins_with("inspect_"):
		_build_cmd_inspect_deck(rec)
	elif sig.begins_with("neutral_npc_"):
		_build_cmd_neutral_npc_notice()
	elif sig.begins_with("enemy_unit_"):
		_build_cmd_enemy_notice(Loc.t("ВРАЖЕСКИЙ ОТРЯД", "ENEMY SQUAD"), Loc.t("Выберите своих воинов и нажмите ПКМ по цели для атаки.", "Select your warriors and right-click the target to attack."))
	else:
		_build_cmd_idle_macro_deck()


func _make_tab_icon_btn(
	tex: Texture2D,
	hotkey_tag: String,
	accent_bg: Color,
	tip_payload: Dictionary
) -> Button:
	var b := Button.new()
	b.text = ""
	b.custom_minimum_size = Vector2(36.0, 30.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.clip_contents = true
	_apply_button_styles(b, accent_bg, COL_GOLD_LINE, 5, 1, 2, 2, false)
	JapaneseUiTheme.attach_button_juice(b, 1.05, 0.95)

	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 3.0
	tr.offset_right = -3.0
	tr.offset_top = 2.0
	tr.offset_bottom = -2.0
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		tr.texture = tex
	b.add_child(tr)

	if not hotkey_tag.is_empty():
		var hk := Label.new()
		hk.text = hotkey_tag
		hk.anchor_left = 1.0
		hk.anchor_right = 1.0
		hk.anchor_top = 1.0
		hk.anchor_bottom = 1.0
		hk.offset_left = -12.0
		hk.offset_right = -2.0
		hk.offset_top = -12.0
		hk.offset_bottom = -1.0
		hk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hk.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		JapaneseUiTheme.style_ui_bold_label(hk, 8, COL_GOLD_BRIGHT)
		hk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(hk)

	_bind_smart_tooltip(b, tip_payload)
	return b


func _build_cmd_construction_deck(lp: Dictionary, has_mixed_military: bool) -> void:
	var cur_age: int = int(lp.get("age", 1))
	var alignment: float = float(lp.get("alignment", 0.0))
	var is_training: bool = _is_training_mode()

	# Row 1: Category Tab Bar + Sleek Visual Icon Buttons [Стоп] [Ремонт] integrated on the right (ZERO wasted utility row!)
	var seg_frame := PanelContainer.new()
	seg_frame.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER_DEEP, COL_GOLD_SOFT, 7, 1, 4, 3))
	_cmd_host.add_child(seg_frame)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 4)
	seg_frame.add_child(top_bar)

	for ci in range(BUILD_CATEGORIES.size()):
		var cat: Dictionary = BUILD_CATEGORIES[ci]
		var active: bool = (ci == _build_cat_idx)
		var tb := _make_compact_btn(Loc.meta_name(cat), "", Vector2(82, 26), COL_LACQUER_CARD, 12, active, false)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_ci: int = ci
		tb.pressed.connect(func() -> void:
			_build_cat_idx = cap_ci
			_mixed_show_orders = false
			_refresh_selection_and_commands(true)
			_play_click()
		)
		top_bar.add_child(tb)

	if has_mixed_military:
		var ob := _make_compact_btn(Loc.t("Отряд →", "Squad →"), "", Vector2(74, 26), Color(0.16, 0.12, 0.22, 0.94), 11, false, false)
		ob.pressed.connect(func() -> void:
			_mixed_show_orders = true
			_refresh_selection_and_commands(true)
			_play_click()
		)
		top_bar.add_child(ob)

	var tab_div := _make_hairline_v(COL_GOLD_SOFT)
	tab_div.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_bar.add_child(tab_div)

	var stop_ico := _make_tab_icon_btn(
		_load_ui_glyph("cmd_stop.png"), "X", Color(0.165, 0.105, 0.115, 0.96),
		{
			"title": "Стоп",
			"kanji": "停止",
			"hotkey": "X",
			"icon": "cmd_stop.png",
			"body": "Немедленно остановить выделенных крестьян и отменить текущее задание.",
		}
	)
	stop_ico.pressed.connect(func() -> void:
		_issue_stop_command()
		_play_click()
	)
	top_bar.add_child(stop_ico)

	var rep_tex := _load_ui_glyph("ic_build.png")
	if rep_tex == null:
		rep_tex = _load_icon("icons/bldg_jp_house.png")
	var rep_ico := _make_tab_icon_btn(
		rep_tex, "", Color(0.105, 0.185, 0.135, 0.96),
		{
			"title": "Ремонт постройки",
			"kanji": "修理",
			"body": "Отправить выделенных крестьян чинить ближайшую повреждённую постройку (или ПКМ по зданию).\nПоворот чертежа: [R] / [Space] · Очередь: [Shift] · Отмена: ПКМ.",
		}
	)
	rep_ico.pressed.connect(func() -> void:
		_issue_nearest_repair_command()
		_play_click()
	)
	top_bar.add_child(rep_ico)

	# Row 2: Crisp Compact Building Cards (4 cols × 50px height -> ALL 7-8 Economy buildings fit with ZERO vertical scrollbar!)
	var cat_spec: Dictionary = BUILD_CATEGORIES[clampi(_build_cat_idx, 0, BUILD_CATEGORIES.size() - 1)]
	var cat_keys: Array = cat_spec["keys"]
	var added_keys: Dictionary = {}
	var items: Array[Dictionary] = []
	for raw_k in cat_keys:
		var target_key: String = str(raw_k)
		var bmeta := _find_building_meta_by_key(target_key)
		if bmeta.is_empty():
			continue
		var actual_key: String = str(bmeta.get("key", target_key))
		if added_keys.has(actual_key):
			continue
		added_keys[actual_key] = true
		items.append({ "key": actual_key, "meta": bmeta })

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cmd_host.add_child(scroll)

	var center_wrap := VBoxContainer.new()
	center_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll.add_child(center_wrap)

	var grid := GridContainer.new()
	grid.columns = 4 if items.size() >= 7 else (3 if items.size() >= 3 else maxi(2, items.size()))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	center_wrap.add_child(grid)

	for it in items:
		var actual_key: String = str(it["key"])
		var bmeta: Dictionary = it["meta"]
		var bname: String = Loc.meta_name(bmeta)
		if bname.is_empty():
			bname = actual_key
		var age_req: int = int(bmeta.get("age_req", 1))
		var oni_req: float = float(bmeta.get("required_oni_karma", 0.0))
		var locked_oni: bool = (not is_training) and (oni_req > 0.0 and (-alignment) < oni_req)
		var locked_age: bool = (not is_training) and (cur_age < age_req)
		var locked_tc_cap: bool = false
		var tc_cap_note: String = ""
		if (not is_training) and (actual_key == "town_center" or actual_key == "tc") and world != null:
			var tc_cap := 3 if cur_age >= 4 else (2 if cur_age >= 2 else 1)
			var tc_cur := 0
			for brec_tc in world._bldg_pool.values():
				if int(brec_tc.get("team", -1)) == world.local_team and int(brec_tc.get("kind", -1)) == 0 and float(brec_tc.get("hp", 0.0)) > 0.0:
					tc_cur += 1
			if tc_cur >= tc_cap:
				locked_tc_cap = true
				if cur_age < 2:
					tc_cap_note = Loc.t("Лимит %d/%d · II эп.", "Cap %d/%d · Age II") % [tc_cur, tc_cap]
				elif cur_age < 4:
					tc_cap_note = Loc.t("Лимит %d/%d · IV эп.", "Cap %d/%d · Age IV") % [tc_cur, tc_cap]
				else:
					tc_cap_note = Loc.t("Макс. %d/%d", "Max %d/%d") % [tc_cur, tc_cap]
		var locked: bool = locked_oni or locked_age or locked_tc_cap

		var lock_txt: String = ""
		if locked_oni:
			lock_txt = Loc.t("Они ≥ %.0f", "Oni ≥ %.0f") % oni_req
		elif locked_age:
			var r_age: int = clampi(age_req, 1, 4)
			lock_txt = Loc.t("Эпоха %s", "Age %s") % str(AGE_META[r_age]["roman"])
		elif locked_tc_cap:
			lock_txt = tc_cap_note

		var accent := Color(0.22, 0.09, 0.11, 0.94) if oni_req > 0.0 else COL_LACQUER_CARD
		var card_min := Vector2(128.0, 50.0) if grid.columns == 4 else Vector2(168.0, 52.0)
		var tile := _make_cmd_tile(bname, lock_txt, str(bmeta.get("icon_path", "")), card_min, accent, locked, false, COL_MUTED, bmeta, false)
		var tip_payload := {
			"title": bname,
			"costs": bmeta,
			"body": Loc.meta_desc(bmeta) + "\n" + Loc.t("Поворот чертежа: [R] / [Space] · Привязка к зданию и очередь: [Shift]", "Rotate blueprint: [R] / [Space] · Snap & Queue: [Shift]"),
		}
		if not lock_txt.is_empty():
			tip_payload["status"] = Loc.t("Требуется: %s", "Requires: %s") % lock_txt
			tip_payload["status_col"] = Color(0.95, 0.56, 0.44)
		_bind_smart_tooltip(tile, tip_payload)
		var cap_bk: String = actual_key
		var cap_rad: float = float(bmeta.get("radius", 2.5))
		tile.pressed.connect(func() -> void:
			_cancel_hud_target_mode()
			cam_input.start_build_mode(cap_bk, cap_rad)
			_play_click()
		)
		grid.add_child(tile)


func _build_cmd_military_deck(lp: Dictionary, is_hero: bool, has_stealth: bool, has_villager_tab: bool, show_formations: bool, has_detonate: bool = false) -> void:
	var show_sunmo: bool = bool(lp.get("sunmo_unlocked", false)) or _is_training_mode()
	# Commanders can ONLY be summoned from Barracks (Dojo / Archery / Stable), NEVER from regular units!
	var cmd_cand: Dictionary = {}
	var has_commander: bool = false
	var specials_count: int = (1 if has_stealth else 0) + (1 if has_detonate else 0) + (1 if show_sunmo else 0)
	var has_specials: bool = (specials_count > 0)
	var use_two_rows: bool = (not is_hero) and (show_formations or specials_count >= 2)

	# Compute true interior height inside _center_dock (NO artificial upward clamp to 132px!)
	# so headers & captions NEVER clip at 124px, 160px, 196px (default), or 260px!
	var real_inner_h: float = maxf(96.0, _hud_bottom_height - (48.0 if has_villager_tab else 24.0))
	var vp_w: float = get_viewport().get_visible_rect().size.x if get_viewport() != null else 1920.0
	var map_w: float = _minimap_frame.custom_minimum_size.x if _minimap_frame != null else 185.0
	var brush_w: float = _brush_card.custom_minimum_size.x if _brush_card != null else 390.0
	var sel_w: float = _sel_pane.custom_minimum_size.x if _sel_pane != null else 310.0
	var avail_cmd_w: float = maxf(440.0, vp_w - map_w - brush_w - sel_w - 134.0)
	var tiles_in_row: float = 4.0 + (float(specials_count) if use_two_rows else (3.0 + float(specials_count)))
	var max_w_tile: float = clampf((avail_cmd_w - 58.0 - tiles_in_row * 10.0) / maxf(4.0, tiles_in_row), 36.0, 84.0)

	var skill_h: float = clampf(real_inner_h * 0.34, 42.0, 56.0)
	var tile_sz: float = 72.0
	if is_hero:
		tile_sz = minf(clampf(real_inner_h - skill_h - 40.0, 36.0, 68.0), max_w_tile)
	elif use_two_rows:
		tile_sz = minf(clampf((real_inner_h - 70.0) * 0.5, 32.0, 66.0), max_w_tile)
	else:
		tile_sz = minf(clampf(real_inner_h - 40.0, 42.0, 82.0), max_w_tile)
	var compact_deck: bool = (tile_sz < 56.0) or (use_two_rows and real_inner_h < 216.0)
	var tile_sep: int = 6 if compact_deck else (7 if tile_sz < 68.0 else 8)
	_cmd_host.add_theme_constant_override("separation", 4 if (is_hero or has_villager_tab) else 6)

	# Hero Skills Row ([1] [2] [3] [4]) scaled dynamically to skill_h with cooldown sweep & mana cost badges
	if is_hero:
		var skill_compact: bool = (skill_h < 50.0) or compact_deck
		var skill_icon_sz: float = maxf(24.0, skill_h - 14.0)
		var skill_badge_sz: float = skill_icon_sz + 4.0
		var skill_row := HBoxContainer.new()
		skill_row.add_theme_constant_override("separation", 6)
		_cmd_host.add_child(skill_row)

		for si in range(4):
			var is_ult: bool = (si == 3)
			var accent := Color(0.22, 0.10, 0.12, 0.95) if is_ult else Color(0.10, 0.11, 0.16, 0.95)
			var sb := Button.new()
			sb.custom_minimum_size = Vector2(0.0, skill_h)
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.clip_contents = true
			_apply_button_styles(sb, accent, COL_GOLD_LINE if is_ult else COL_GOLD_SOFT, 6, 1, 5, 2)

			# Cooldown sweep overlay (shrinks cleanly from top as skill cools down)
			var sweep := ColorRect.new()
			sweep.color = Color(0.03, 0.025, 0.04, 0.68)
			sweep.anchor_left = 0.0
			sweep.anchor_right = 1.0
			sweep.anchor_top = 0.0
			sweep.anchor_bottom = 0.0
			sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sweep.visible = false
			sb.add_child(sweep)

			var shb := HBoxContainer.new()
			shb.set_anchors_preset(Control.PRESET_FULL_RECT)
			shb.offset_left = 5
			shb.offset_right = -5
			shb.offset_top = 3
			shb.offset_bottom = -3
			shb.add_theme_constant_override("separation", 6 if skill_compact else 7)
			shb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sb.add_child(shb)

			var sbadge := _make_ink_icon_badge("", skill_badge_sz, skill_icon_sz, COL_GOLD_LINE if is_ult else COL_GOLD_SOFT, false)
			shb.add_child(sbadge["frame"])
			var sic := sbadge["icon"] as TextureRect

			var svb := VBoxContainer.new()
			svb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			svb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			svb.add_theme_constant_override("separation", 0 if skill_compact else 1)
			svb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shb.add_child(svb)

			var stl := Label.new()
			stl.text = "Навык %d" % (si + 1)
			stl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			stl.clip_text = false
			stl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			JapaneseUiTheme.style_ui_bold_label(stl, 11 if skill_compact else 12, COL_GOLD_BRIGHT if is_ult else COL_HEADING)
			stl.add_theme_constant_override("line_spacing", -1)
			stl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			svb.add_child(stl)

			var scd := Label.new()
			scd.text = "Готово"
			JapaneseUiTheme.style_ui_bold_label(scd, 10 if skill_compact else 11, COL_SPIRIT)
			scd.mouse_filter = Control.MOUSE_FILTER_IGNORE
			svb.add_child(scd)

			# Quiet corner hotkey badge (1..4)
			var shk := Label.new()
			shk.text = str(si + 1)
			shk.anchor_left = 1.0
			shk.anchor_right = 1.0
			shk.anchor_top = 0.0
			shk.anchor_bottom = 0.0
			shk.offset_left = -20.0
			shk.offset_right = -5.0
			shk.offset_top = 2.0
			shk.offset_bottom = 16.0
			shk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			JapaneseUiTheme.style_ui_bold_label(shk, 10 if skill_compact else 11, COL_GOLD_BRIGHT)
			shk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sb.add_child(shk)

			var cap_slot: int = si
			sb.pressed.connect(func() -> void:
				if _active_hero_id >= 0:
					_cancel_hud_target_mode()
					if cam_input.has_method("try_trigger_hero_skill"):
						cam_input.call("try_trigger_hero_skill", cap_slot)
					else:
						cam_input.start_hero_skill(_active_hero_id, cap_slot)
					_play_click()
			)
			skill_row.add_child(sb)
			_hero_skill_btns.append(sb)
			_hero_skill_title_lbls.append(stl)
			_hero_skill_cd_lbls.append(scd)
			_hero_skill_icon_rects.append(sic)
			_hero_skill_sweeps.append(sweep)

	# Show compact switch-back header ONLY when mixed with Villagers (clusters already carry crisp Edo headers!)
	if has_villager_tab:
		var top_hdr := HBoxContainer.new()
		top_hdr.add_theme_constant_override("separation", 6)
		_cmd_host.add_child(top_hdr)

		var hdr_lbl := Label.new()
		hdr_lbl.text = "Тактика отряда · 戦術" if show_formations else "Приказы и стойка · 命令"
		hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hdr_lbl.clip_text = true
		hdr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		JapaneseUiTheme.style_ui_bold_label(hdr_lbl, 11, COL_GOLD_BRIGHT)
		top_hdr.add_child(hdr_lbl)

		var vb_btn := _make_compact_btn("← Стройка", "", Vector2(86, 22), COL_LACQUER_CARD, 11, false, false)
		_bind_smart_tooltip(vb_btn, {
			"title": "Меню строительства",
			"kanji": "建築",
			"body": "Вернуться к панели возведения построек крестьянами.",
		})
		vb_btn.pressed.connect(func() -> void:
			_mixed_show_orders = false
			_refresh_selection_and_commands(true)
			_play_click()
		)
		top_hdr.add_child(vb_btn)

	# Full-Width Distributed Ukiyo-e Icon Deck (SIZE_EXPAND_FILL clusters + crisp gold hairline dividers + neat captions!)
	var deck_wrap := VBoxContainer.new()
	deck_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	deck_wrap.add_theme_constant_override("separation", 4 if (use_two_rows or compact_deck or is_hero) else 6)
	_cmd_host.add_child(deck_wrap)

	var row_top := HBoxContainer.new()
	row_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_top.add_theme_constant_override("separation", 8)
	deck_wrap.add_child(row_top)

	# --- CLUSTER 1: Приказы (Attack-Move [F], Patrol [P], Stop [X], Hold [Z]) ---
	var g_orders := _make_cmd_art_cluster(row_top, "Приказы · 命令", tile_sep, 4.0, compact_deck)

	var atk_btn := _add_captioned_art_tile(
		g_orders, "cmd_attack_move.png", "F", "Атака", tile_sz, Color(0.24, 0.085, 0.085, 0.96),
		{
			"title": "Атака в движении",
			"kanji": "突撃",
			"hotkey": "F",
			"icon": "cmd_attack_move.png",
			"body": "Двигаться к указанной точке, вступая в бой со всеми врагами на пути.",
		},
		false, compact_deck
	)
	atk_btn.pressed.connect(func() -> void:
		_start_attack_move_mode()
		_play_click()
	)

	var pat_btn := _add_captioned_art_tile(
		g_orders, "cmd_patrol.png", "P", "Патруль", tile_sz, Color(0.10, 0.125, 0.185, 0.96),
		{
			"title": "Патруль",
			"kanji": "巡回",
			"hotkey": "P",
			"icon": "cmd_patrol.png",
			"body": "Непрерывно патрулировать маршрут между текущей и выбранной точкой, перехватывая врагов.",
		},
		false, compact_deck
	)
	pat_btn.pressed.connect(func() -> void:
		_start_patrol_mode()
		_play_click()
	)

	var stop_btn := _add_captioned_art_tile(
		g_orders, "cmd_stop.png", "X", "Стоп", tile_sz, Color(0.145, 0.105, 0.115, 0.96),
		{
			"title": "Стоп",
			"kanji": "停止",
			"hotkey": "X",
			"icon": "cmd_stop.png",
			"body": "Немедленно отменить текущий приказ и остановить отряд на месте.",
		},
		false, compact_deck
	)
	stop_btn.pressed.connect(func() -> void:
		_issue_stop_command()
		_play_click()
	)

	var hold_btn := _add_captioned_art_tile(
		g_orders, "cmd_hold.png", "Z", "Держать", tile_sz, Color(0.165, 0.130, 0.085, 0.96),
		{
			"title": "Держать позицию",
			"kanji": "死守",
			"hotkey": "Z",
			"icon": "cmd_hold.png",
			"body": "Остановиться, перевести отряд в стойку «Стоять на месте» и не преследовать врага.",
		},
		false, compact_deck
	)
	hold_btn.pressed.connect(func() -> void:
		_issue_hold_position_command()
		_play_click()
	)

	# --- Layout: Hero places Orders | Stances | Specials cleanly across ONE full-width row;
	#     Multi-unit Military squads place Orders | Specials on Row 1 and Stances | Formations on Row 2;
	#     Single Military unit places Orders | Stances | Specials cleanly across ONE full-width row (or 2 if Specials > 2)! ---
	var stance_parent_row: HBoxContainer = row_top
	if use_two_rows:
		if has_specials:
			var sep_top := _make_hairline_v(COL_GOLD_LINE)
			sep_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
			row_top.add_child(sep_top)
			_populate_cmd_specials_cluster(row_top, tile_sz, tile_sep, cmd_cand, has_stealth, show_sunmo, specials_count, compact_deck, has_detonate)

		var row_bot := HBoxContainer.new()
		row_bot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_bot.add_theme_constant_override("separation", 8)
		deck_wrap.add_child(row_bot)
		stance_parent_row = row_bot
	else:
		var sep_h1 := _make_hairline_v(COL_GOLD_LINE)
		sep_h1.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row_top.add_child(sep_h1)

	# --- CLUSTER 2: Стойки (Aggressive, Defensive, Stand Ground) ---
	var g_stance := _make_cmd_art_cluster(stance_parent_row, "Стойки · 構", tile_sep, 3.0, compact_deck)
	var stance_specs := [
		{
			"idx": 0, "key": "aggressive", "icon": "cmd_stance_aggressive.png", "cap": "Натиск",
			"bg": Color(0.20, 0.085, 0.090, 0.95),
			"title": "Агрессивная стойка", "kanji": "猛攻",
			"body": "Воины свободно замечают врагов, преследуют их и вступают в бой без приказа.",
		},
		{
			"idx": 1, "key": "defensive", "icon": "cmd_stance_defensive.png", "cap": "Защита",
			"bg": Color(0.095, 0.115, 0.185, 0.95),
			"title": "Защитная стойка", "kanji": "防御",
			"body": "Отряд контратакует ближайших врагов и возвращается на исходную позицию, не увлекаясь погоней.",
		},
		{
			"idx": 2, "key": "stand_ground", "icon": "cmd_stance_stand.png", "cap": "На месте",
			"bg": Color(0.135, 0.125, 0.105, 0.95),
			"title": "Стоять на месте", "kanji": "不動",
			"body": "Строго удерживать занятый рубеж: атаковать врагов только в пределах досягаемости оружия.",
		},
	]
	for st_sp in stance_specs:
		var sidx: int = int(st_sp["idx"])
		var skey: String = str(st_sp["key"])
		var b := _add_captioned_art_tile(
			g_stance, str(st_sp["icon"]), "", str(st_sp["cap"]), tile_sz, st_sp["bg"] as Color,
			{
				"title": str(st_sp["title"]),
				"kanji": str(st_sp["kanji"]),
				"icon": str(st_sp["icon"]),
				"body": str(st_sp["body"]),
			},
			false, compact_deck
		)
		var cap_sidx: int = sidx
		var cap_skey: String = skey
		b.pressed.connect(func() -> void:
			_cmd_set_stance(world.selected_unit_ids, cap_skey)
			for u in world.selected_unit_ids:
				_local_unit_stance[u] = cap_sidx
			_apply_active_row_highlight(_stance_btns, cap_sidx)
			_play_click()
		)
		_stance_btns.append(b)
		if sidx == 0:
			_btn_stance_aggressive = b
		elif sidx == 1:
			_btn_stance_defensive = b
		elif sidx == 2:
			_btn_stance_stand = b

	# Single-row Specials cluster right beside Stances!
	if (not use_two_rows) and has_specials:
		var sep_h2 := _make_hairline_v(COL_GOLD_LINE)
		sep_h2.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row_top.add_child(sep_h2)
		_populate_cmd_specials_cluster(row_top, tile_sz, tile_sep, cmd_cand, has_stealth, show_sunmo, specials_count, compact_deck, has_detonate)

	# --- CLUSTER 3: Строй / Построения (Line, Box, Scatter — shown for multi-unit squads!) ---
	if show_formations:
		var sep_form := _make_hairline_v(COL_GOLD_LINE)
		sep_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
		stance_parent_row.add_child(sep_form)

		var g_form := _make_cmd_art_cluster(stance_parent_row, "Строй · 陣", tile_sep, 3.0, compact_deck)
		var form_specs := [
			{
				"idx": 0, "key": "line", "icon": "cmd_form_line.png", "cap": "Шеренга",
				"bg": Color(0.155, 0.125, 0.080, 0.95),
				"title": "Шеренга", "kanji": "横陣",
				"body": "Широкий прямой боевой фронт для сокрушительного натиска и одновременного залпа.",
			},
			{
				"idx": 1, "key": "box", "icon": "cmd_form_box.png", "cap": "Каре",
				"bg": Color(0.145, 0.115, 0.088, 0.95),
				"title": "Каре", "kanji": "方陣",
				"body": "Плотная круговая оборона щитами наружу: защищает стрелков и центр построения от кавалерии.",
			},
			{
				"idx": 2, "key": "staggered", "icon": "cmd_form_scatter.png", "cap": "Рассып.",
				"bg": Color(0.150, 0.110, 0.095, 0.95),
				"title": "Рассыпной строй", "kanji": "散開",
				"body": "Рассредоточенное построение с широкими интервалами — снижает потери от сплеш-урона и осадных залпов.",
			},
		]
		for fm_sp in form_specs:
			var fidx: int = int(fm_sp["idx"])
			var fkey: String = str(fm_sp["key"])
			var b := _add_captioned_art_tile(
				g_form, str(fm_sp["icon"]), "", str(fm_sp["cap"]), tile_sz, fm_sp["bg"] as Color,
				{
					"title": str(fm_sp["title"]),
					"kanji": str(fm_sp["kanji"]),
					"icon": str(fm_sp["icon"]),
					"body": str(fm_sp["body"]),
				},
				false, compact_deck
			)
			var cap_fidx: int = fidx
			var cap_fkey: String = fkey
			b.pressed.connect(func() -> void:
				_cmd_set_formation(world.selected_unit_ids, cap_fkey)
				for u in world.selected_unit_ids:
					_local_unit_formation[u] = cap_fidx
				_apply_active_row_highlight(_formation_btns, cap_fidx)
				_play_click()
			)
			_formation_btns.append(b)
			if fidx == 0:
				_btn_form_line = b
			elif fidx == 1:
				_btn_form_box = b
			elif fidx == 2:
				_btn_form_scatter = b


func _populate_cmd_specials_cluster(
	parent_row: HBoxContainer,
	tile_sz: float,
	tile_sep: int,
	cmd_cand: Dictionary,
	has_stealth: bool,
	show_sunmo: bool,
	specials_count: int = 1,
	compact: bool = false,
	has_detonate: bool = false
) -> void:
	var stretch_w: float = maxf(1.0, float(specials_count))
	var g_spec := _make_cmd_art_cluster(parent_row, "Особые · 秘", tile_sep, stretch_w, compact)

	if not cmd_cand.is_empty():
		var cmd_uid: int = int(cmd_cand["uid"])
		var cmd_meta: Dictionary = cmd_cand["meta"] as Dictionary
		var cmd_uname: String = str(cmd_meta.get("name", "Воин"))
		var cmd_costs := _compute_commander_cost_dict(cmd_meta)
		var cmd_tip := {
			"title": "Призвать командира отряда",
			"kanji": "旗",
			"icon": "cmd_commander.png",
			"costs": cmd_costs,
			"body": (
				"Призывает командира «%s» с боевым знаменем клана (Сасимоно) за спиной (+25%% HP).\n"
				+ "Аура (радиус 10.5м) усиливает союзников того же типа: +15%% урон, +10%% скорость, +1 броня."
			) % cmd_uname,
		}
		if _is_training_mode():
			cmd_tip["status"] = "Бесплатно · Режим тренировки"
			cmd_tip["status_col"] = COL_SPIRIT
		var cmd_btn := _add_captioned_art_tile(g_spec, "cmd_commander.png", "", "Командир", tile_sz, Color(0.24, 0.155, 0.065, 0.96), cmd_tip, false, compact)
		var cap_cmd_uid: int = cmd_uid
		cmd_btn.pressed.connect(func() -> void:
			_cmd_summon_squad_commander(cap_cmd_uid)
		)
		_btn_commander = cmd_btn

	if has_stealth:
		var st_btn := _add_captioned_art_tile(
			g_spec, "cmd_stealth.png", "", "Скрыт.", tile_sz, Color(0.185, 0.105, 0.255, 0.96),
			{
				"title": "Скрытность Синоби",
				"kanji": "忍隠",
				"icon": "cmd_stealth.png",
				"body": "Активировать покров теней Синоби / Дзёнина Ига: воины становятся невидимыми для врага до первого удара или обнаружения башней.",
			},
			false, compact
		)
		st_btn.pressed.connect(func() -> void:
			_cmd_activate_stealth(world.selected_unit_ids)
			_play_click()
		)
		_btn_stealth = st_btn

	if has_detonate:
		var det_btn := _add_captioned_art_tile(
			g_spec, "unit_ram_bomb_cart.png", "B", Loc.t("Взрыв 265/680", "Blast 265/680"), tile_sz, Color(0.42, 0.11, 0.08, 0.96),
			{
				"title": Loc.t("Подрыв бараньей повозки [B]", "Detonate Trojan Ram Cart [B]"),
				"kanji": "爆破",
				"hotkey": "B",
				"icon": "unit_ram_bomb_cart.png",
				"body": Loc.t(
					"Мгновенно подрывает скрытый динамит под баранами: 265 урона войскам / 680 зданиям.\nВНИМАНИЕ: задевает врагов, СВОИ войска и мирных крестьян (союзники не страдают).",
					"Detonates hidden dynamite: 265 dmg vs troops / 680 vs buildings.\nWARNING: hits enemies, YOUR OWN units/buildings, and neutral peasants (allied teammates are spared)."
				),
			},
			false, compact
		)
		det_btn.pressed.connect(func() -> void:
			_cmd_detonate_cart(world.selected_unit_ids)
			_play_click()
		)

	if show_sunmo:
		var sm_btn := _add_captioned_art_tile(
			g_spec, "cmd_sunmo.png", "U", "Суньмо", tile_sz, Color(0.105, 0.195, 0.155, 0.96),
			{
				"title": "Дар Богини Суньмо",
				"kanji": "孫母の恵み",
				"hotkey": "U",
				"icon": "cmd_sunmo.png",
				"cd": 180,
				"body": "Призвать священное перемирие на всей карте на 30 секунд: останавливает все сражения и исцеляет дух союзников.",
			},
			false, compact
		)
		sm_btn.pressed.connect(_try_cast_sunmo_gift)
		_btn_sunmo = sm_btn


func _make_cmd_art_cluster(parent_row: HBoxContainer, title_text: String, tile_sep: int = 8, stretch_ratio: float = 1.0, compact: bool = false) -> HBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_stretch_ratio = stretch_ratio
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.add_theme_constant_override("separation", 2 if compact else 3)
	parent_row.add_child(vb)

	var lbl := Label.new()
	lbl.text = title_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	JapaneseUiTheme.style_ui_bold_label(lbl, 10 if compact else 11, Color(0.92, 0.82, 0.58, 0.96))
	vb.add_child(lbl)

	var tiles := HBoxContainer.new()
	tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", tile_sep)
	vb.add_child(tiles)
	return tiles


func _add_captioned_art_tile(
	parent_row: HBoxContainer,
	icon_filename: String,
	hotkey_tag: String,
	caption: String,
	tile_sz: float,
	accent_bg: Color,
	tip_payload: Dictionary,
	active: bool = false,
	compact: bool = false
) -> Button:
	var is_compact: bool = compact or (tile_sz < 56.0)
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.add_theme_constant_override("separation", 1 if is_compact else 2)
	parent_row.add_child(cell)

	var btn := _make_cmd_art_tile(icon_filename, hotkey_tag, tile_sz, accent_bg, tip_payload, active)
	cell.add_child(btn)

	if not caption.is_empty():
		var cap := Label.new()
		cap.text = caption
		cap.custom_minimum_size = Vector2(tile_sz + (4.0 if tile_sz < 50.0 else 0.0), 0.0)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.clip_text = true
		cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.add_theme_font_size_override("font_size", 11 if is_compact else 12)
		cap.add_theme_color_override("font_color", Color(0.96, 0.93, 0.85))
		cap.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.82))
		cap.add_theme_constant_override("shadow_offset_y", 1)
		cell.add_child(cap)

	return btn


func _make_cmd_art_tile(
	icon_filename: String,
	hotkey_tag: String,
	tile_sz: float,
	accent_bg: Color,
	tip_payload: Dictionary,
	active: bool = false
) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(tile_sz, tile_sz)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.clip_contents = true
	b.set_meta("_cmd_base_bg", accent_bg)
	_apply_button_styles(b, accent_bg, COL_GOLD_BRIGHT if active else COL_GOLD_LINE, 8 if tile_sz >= 68.0 else 7, 2 if active else 1, 2, 2, active)
	JapaneseUiTheme.attach_button_juice(b, 1.05, 0.95)

	var inset: float = 3.0 if tile_sz >= 44.0 else 2.5
	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = inset
	tr.offset_right = -inset
	tr.offset_top = inset
	tr.offset_bottom = -inset
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = _load_icon(icon_filename) if icon_filename.contains("/") else _load_ui_glyph(icon_filename)
	if tex == null:
		tex = _load_ui_glyph(icon_filename) if icon_filename.contains("/") else _load_icon("icons/" + icon_filename)
	if tex != null:
		tr.texture = tex
	b.add_child(tr)

	if not hotkey_tag.is_empty():
		var hk_w: float = 21.0 if tile_sz >= 68.0 else (15.0 if tile_sz < 42.0 else 18.0)
		var hk_h: float = 19.0 if tile_sz >= 68.0 else (14.0 if tile_sz < 42.0 else 16.0)
		var hk_pill := PanelContainer.new()
		hk_pill.anchor_left = 1.0
		hk_pill.anchor_right = 1.0
		hk_pill.anchor_top = 1.0
		hk_pill.anchor_bottom = 1.0
		hk_pill.offset_left = -(hk_w + 2.0)
		hk_pill.offset_right = -2.0
		hk_pill.offset_top = -(hk_h + 2.0)
		hk_pill.offset_bottom = -2.0
		hk_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk_pill.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.045, 0.040, 0.058, 0.94), COL_GOLD_LINE, 4, 1, 2, 0))
		b.add_child(hk_pill)

		var hk_lbl := Label.new()
		hk_lbl.text = hotkey_tag
		hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hk_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		JapaneseUiTheme.style_ui_bold_label(hk_lbl, 11 if tile_sz >= 68.0 else 10, COL_GOLD_BRIGHT)
		hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk_pill.add_child(hk_lbl)

	_bind_smart_tooltip(b, tip_payload)
	return b


func _make_labeled_cmd_row(parent: Control, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(76.0, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", COL_MUTED)
	row.add_child(lbl)

	var btns := HBoxContainer.new()
	btns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_theme_constant_override("separation", 6)
	row.add_child(btns)
	return btns


func _update_stance_formation_highlights(lead_uid: int, rec: Dictionary) -> void:
	if not _stance_btns.is_empty():
		var st_idx: int = int(rec.get("stance", _local_unit_stance.get(lead_uid, 0)))
		_apply_active_row_highlight(_stance_btns, clampi(st_idx, 0, _stance_btns.size() - 1))
	if not _formation_btns.is_empty():
		var fm_idx: int = int(rec.get("formation", _local_unit_formation.get(lead_uid, 0)))
		_apply_active_row_highlight(_formation_btns, clampi(fm_idx, 0, _formation_btns.size() - 1))


func _apply_active_row_highlight(btns: Array[Button], active_idx: int) -> void:
	for i in range(btns.size()):
		var b: Button = btns[i]
		if b == null or not is_instance_valid(b):
			continue
		var is_act: bool = (i == active_idx)
		var base_bg: Color = b.get_meta("_cmd_base_bg", COL_LACQUER_CARD) as Color
		_apply_button_styles(b, base_bg, COL_GOLD_BRIGHT if is_act else COL_GOLD_LINE, 7, 2 if is_act else 1, 2, 2, is_act)


func _update_hero_skill_bar_live(hero_id: int, meta: Dictionary) -> void:
	var snap: Dictionary = world.latest_snapshot
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var idx: int = ids.find(hero_id)
	var lvl: int = 1
	var mana: float = 100.0
	var max_mana: float = 100.0
	if idx >= 0:
		var lvls: PackedInt32Array = snap.get("unit_hero_levels", PackedInt32Array())
		var m_arr: PackedFloat32Array = snap.get("unit_hero_mana", PackedFloat32Array())
		var mm_arr: PackedFloat32Array = snap.get("unit_hero_max_mana", PackedFloat32Array())
		if idx < lvls.size():
			lvl = lvls[idx]
		if idx < m_arr.size():
			mana = m_arr[idx]
		if idx < mm_arr.size():
			max_mana = maxf(1.0, mm_arr[idx])

	# Update Left Card Hero Mana & Level Bar
	if _sel_mana_bar != null and _sel_mana_text != null:
		_sel_mana_bar.max_value = max_mana
		_sel_mana_bar.value = clampf(mana, 0.0, max_mana)
		_sel_mana_text.text = "Ур. %d · Мана %d / %d" % [lvl, int(mana), int(max_mana)]

	# Update Hero Skill Buttons ([1]..[4]) with cooldown progress curtain, mana & active targeting glow!
	var cds: PackedFloat32Array = world.sim_bridge.GetUnitHeroCooldowns(hero_id) if (world.sim_bridge != null and not _is_net_client()) else PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var active_target_slot: int = -1
	if cam_input != null:
		if cam_input.has_method("get_active_hero_skill_slot"):
			active_target_slot = int(cam_input.call("get_active_hero_skill_slot"))
		elif cam_input.input_mode == RtsCameraInput.InputMode.HERO_SKILL and cam_input.pending_hero_id == hero_id:
			active_target_slot = cam_input.pending_hero_slot

	var skills: Array = meta.get("skills", [])
	for i in range(mini(4, mini(skills.size(), _hero_skill_btns.size()))):
		var sk: Dictionary = skills[i]
		var btn := _hero_skill_btns[i]
		var cd_v: float = cds[i] if i < cds.size() else 0.0
		var max_cd: float = maxf(1.0, float(sk.get("cooldown", 15.0)))
		var mcost: float = float(sk.get("mana_cost", 0.0))
		var short_nm: String = Loc.translate_text(str(sk.get("short_label", Loc.meta_name(sk))))
		_hero_skill_title_lbls[i].text = short_nm
		var no_mana: bool = mana < mcost
		var on_cd: bool = cd_v > 0.1
		var is_targeting: bool = (active_target_slot == i) and not on_cd and not no_mana
		var sk_tip := {
			"title": Loc.meta_name(sk),
			"kanji": str(sk.get("kanji", "")),
			"hotkey": str(i + 1),
			"mana": int(round(mcost)),
			"cd": int(round(max_cd)),
			"body": Loc.meta_desc(sk),
			"is_ultimate": (i == 3),
		}
		if on_cd:
			sk_tip["status"] = Loc.t("Перезарядка: %.1f сек", "Cooldown: %.1f s") % cd_v if cd_v < 5.0 else (Loc.t("Перезарядка: %.0f сек", "Cooldown: %.0f s") % cd_v)
			sk_tip["status_col"] = COL_GOLD_BRIGHT
		elif no_mana:
			sk_tip["status"] = Loc.t("Недостаточно маны (%d / %d)", "Not enough mana (%d / %d)") % [int(mana), int(round(mcost))]
			sk_tip["status_col"] = Color(0.95, 0.48, 0.44)
		elif is_targeting:
			sk_tip["status"] = Loc.t("Выберите цель на поле боя (ЛКМ)", "Select target on battlefield (LMB)")
			sk_tip["status_col"] = COL_SPIRIT
		_bind_smart_tooltip(btn, sk_tip)
		var tex := _load_icon(str(sk.get("icon_path", "")))
		if tex != null:
			_hero_skill_icon_rects[i].texture = tex

		btn.disabled = on_cd or no_mana

		# Highlight currently targeted hero skill slot with luminous gold border
		var prev_tgt: bool = bool(btn.get_meta("_skill_tgt_glow", false))
		if prev_tgt != is_targeting:
			btn.set_meta("_skill_tgt_glow", is_targeting)
			var is_ult: bool = (i == 3)
			var base_acc := Color(0.22, 0.10, 0.12, 0.95) if is_ult else Color(0.10, 0.11, 0.16, 0.95)
			_apply_button_styles(btn, base_acc, COL_GOLD_LINE if is_ult else COL_GOLD_SOFT, 6, 1, 5, 4, is_targeting)

		# Visual cooldown progress curtain
		if i < _hero_skill_sweeps.size():
			var sw := _hero_skill_sweeps[i]
			sw.visible = on_cd
			if on_cd:
				sw.anchor_bottom = clampf(cd_v / max_cd, 0.0, 1.0)

		if on_cd:
			_hero_skill_cd_lbls[i].text = "%.1f сек" % cd_v if cd_v < 5.0 else "%.0f сек" % cd_v
			_hero_skill_cd_lbls[i].add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		elif is_targeting:
			_hero_skill_cd_lbls[i].text = "Выбор цели"
			_hero_skill_cd_lbls[i].add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		elif no_mana:
			_hero_skill_cd_lbls[i].text = "%.0f МП" % mcost
			_hero_skill_cd_lbls[i].add_theme_color_override("font_color", Color(0.92, 0.46, 0.42))
		else:
			_hero_skill_cd_lbls[i].text = ("Свободно" if mcost <= 0.1 else "%.0f МП" % mcost)
			_hero_skill_cd_lbls[i].add_theme_color_override("font_color", COL_SPIRIT)


func _build_cmd_building_deck(lp: Dictionary, rec: Dictionary) -> void:
	var bid: int = world.selected_building_id
	if rec.is_empty() or int(rec.get("team", -1)) != world.local_team:
		_build_cmd_enemy_notice("ЧУЖАЯ ПОСТРОЙКА", "Выберите свои отряды и нажмите ПКМ по зданию для осады.")
		return

	var bkind: int = int(rec.get("kind", 0))
	var bmeta: Dictionary = world.buildings_meta[bkind] if bkind >= 0 and bkind < world.buildings_meta.size() else {}
	var cur_age: int = int(lp.get("age", 1))
	var cur_civ: String = str(lp.get("civ", "oda"))
	var is_training: bool = _is_training_mode()

	var train_list: Array = bmeta.get("trainable_units", [])
	var visible_units: Array = []
	for raw_uk in train_list:
		var ukey: String = str(raw_uk)
		var umeta := _find_unit_meta_by_key(ukey)
		if umeta.is_empty():
			continue
		var civ_only: String = str(umeta.get("civ_only", ""))
		if not is_training and not civ_only.is_empty() and civ_only != cur_civ:
			continue
		visible_units.append({ "key": ukey, "meta": umeta })

	# Quick top bar for Rally Point / Garrison / Town Guard / Gate / Altar / Demolish (+50% refund) actions
	_town_guard_btn = null
	var has_rally: bool = not visible_units.is_empty()
	var has_garrison: bool = (bkind in [0, 6, 7, 8, 10, 12, 15, 17])
	var ctrl_bar := HBoxContainer.new()
	ctrl_bar.add_theme_constant_override("separation", 5)
	_cmd_host.add_child(ctrl_bar)

	if has_rally:
		var r_btn := _make_compact_btn("Флажок сбора [ПКМ]", "", Vector2(126, 24), COL_LACQUER_CARD, 10, false, false)
		r_btn.tooltip_text = "Указать флажок сбора (или кликните ПКМ по земле/дереву/ресурсу при выбранном здании)"
		r_btn.pressed.connect(func() -> void:
			_start_rally_point_mode(bid)
			_play_click()
		)
		ctrl_bar.add_child(r_btn)

	var qinfo_b: Dictionary = world.sim_bridge.GetBuildingFrontQueue(bid) if (world != null and world.sim_bridge != null and not _is_net_client()) else {}
	var gar_units_arr: Array = qinfo_b.get("garrisoned_units", []) as Array if (qinfo_b.get("garrisoned_units", null) is Array) else []
	var gar_count: int = int(qinfo_b.get("garrison_count", gar_units_arr.size()))
	var gar_cap: int = int(qinfo_b.get("garrison_cap", int(bmeta.get("garrison_cap", 0))))
	var town_bell_on: bool = bool(qinfo_b.get("town_bell_active", false))

	if bkind == 0:
		# Town Center SINGLE pure-icon toggle button (ZERO text!):
		# Normal -> Town Bell (call nearby villagers to shelter inside TC)
		# Active / Garrisoned -> Ungarrison All (release everyone & send villagers back to work!)
		var is_release_state: bool = town_bell_on or gar_count > 0
		var tb_icon: String = "icons/bldg_jp_gate.png" if is_release_state else "icons/tech_house_lantern.png"
		var tb_bg: Color = Color(0.11, 0.24, 0.16, 0.96) if is_release_state else Color(0.24, 0.17, 0.07, 0.96)
		var tb_tip: Dictionary = {
			"title": "Выпустить всех из усадьбы" if is_release_state else "Колокол тревоги · Спрятать крестьян",
			"kanji": "出陣" if is_release_state else "警鐘",
			"icon": tb_icon,
			"body": (
				"Выпустить всех укрытых крестьян и воинов (%d) из Главной усадьбы и вернуть крестьян к работе." % gar_count
				if is_release_state else
				"Ударить в колокол тревоги: позвать всех ближайших крестьян немедленно укрыться внутри Главной усадьбы."
			),
		}
		var tb_btn := _make_cmd_art_tile(tb_icon, "", 48.0, tb_bg, tb_tip, is_release_state)
		if gar_count > 0:
			var tb_cnt := Label.new()
			tb_cnt.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			tb_cnt.offset_left = -36.0; tb_cnt.offset_right = -3.0; tb_cnt.offset_top = -16.0; tb_cnt.offset_bottom = -1.0
			tb_cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			tb_cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tb_cnt.text = "×%d" % gar_count
			JapaneseUiTheme.style_ui_bold_label(tb_cnt, 12, Color(0.72, 1.0, 0.78))
			tb_btn.add_child(tb_cnt)
		tb_btn.pressed.connect(func() -> void:
			_cmd_town_bell(bid)
			_play_click()
		)
		ctrl_bar.add_child(tb_btn)
	elif has_garrison:
		var ug_btn := _make_cmd_art_tile(
			"icons/bldg_jp_gate.png", "", 48.0, Color(0.11, 0.14, 0.18, 0.96),
			{
				"title": "Выпустить всех",
				"kanji": "出陣",
				"icon": "icons/bldg_jp_gate.png",
				"body": "Мгновенно выпустить всех укрытых в постройке крестьян и воинов.",
			},
			gar_count > 0
		)
		if gar_count > 0:
			var ug_cnt := Label.new()
			ug_cnt.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			ug_cnt.offset_left = -36.0; ug_cnt.offset_right = -3.0; ug_cnt.offset_top = -16.0; ug_cnt.offset_bottom = -1.0
			ug_cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			ug_cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ug_cnt.text = "×%d" % gar_count
			JapaneseUiTheme.style_ui_bold_label(ug_cnt, 12, Color(0.72, 1.0, 0.78))
			ug_btn.add_child(ug_cnt)
		ug_btn.pressed.connect(func() -> void:
			_cmd_ungarrison(bid)
			_play_click()
		)
		ctrl_bar.add_child(ug_btn)

	if bkind == 0:
		var lp_g := world.get_local_player_dict()
		var tg_cd := float(lp_g.get("town_guard_cd", 0.0))
		var gd_btn := _make_cmd_art_tile(
			"icons/unit_samurai.png", "", 48.0, COL_VERMILION_BG,
			{
				"title": "Стража усадьбы · 6 самураев",
				"kanji": "護衛",
				"icon": "icons/unit_samurai.png",
				"body": "Мгновенно и бесплатно призвать 6 стражей-самураев на 60 сек для обороны (перезарядка 5 мин).",
			},
			false
		)
		var tg_dim := ColorRect.new()
		tg_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		tg_dim.color = Color(0.03, 0.02, 0.04, 0.64)
		tg_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tg_dim.visible = tg_cd > 0.5
		gd_btn.add_child(tg_dim)

		var tg_badge := Label.new()
		tg_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		tg_badge.offset_left = -42.0
		tg_badge.offset_right = -3.0
		tg_badge.offset_top = -16.0
		tg_badge.offset_bottom = -1.0
		tg_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tg_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tg_badge.text = ("%d:%02d" % [int(tg_cd) / 60, int(tg_cd) % 60]) if tg_cd > 0.5 else "×6"
		JapaneseUiTheme.style_ui_bold_label(tg_badge, 12, Color(1.0, 0.86, 0.48) if tg_cd > 0.5 else Color(1.0, 0.94, 0.70))
		gd_btn.add_child(tg_badge)
		gd_btn.set_meta("_tg_badge", tg_badge)
		gd_btn.set_meta("_tg_dim", tg_dim)
		gd_btn.disabled = tg_cd > 0.5
		gd_btn.pressed.connect(func() -> void:
			_cmd_call_town_guards(bid)
			_play_click()
		)
		ctrl_bar.add_child(gd_btn)
		_town_guard_btn = gd_btn

	if bkind == 14:
		var is_locked: bool = (int(rec.get("flags", 0)) & 4) != 0
		var lk_btn := _make_compact_btn("Открыть ворота" if is_locked else "Запереть ворота", "", Vector2(124, 24), COL_VERMILION_BG if is_locked else COL_LACQUER_CARD, 10, is_locked, false)
		lk_btn.pressed.connect(func() -> void:
			_cmd_toggle_gate_lock(bid)
			_play_click()
		)
		ctrl_bar.add_child(lk_btn)

	if bkind == 16:
		var pr_btn := _make_compact_btn("Молитва (+Кицунэ)", "", Vector2(128, 24), Color(0.24, 0.18, 0.07, 0.95), 10, false, false)
		pr_btn.tooltip_text = "Молитва Богине Кицунэ (+24..+30 Кармы Света и Дух Ками)"
		pr_btn.pressed.connect(func() -> void:
			_cmd_pray_altar(bid)
			_play_click()
		)
		ctrl_bar.add_child(pr_btn)

	var dm_sp := Control.new()
	dm_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_bar.add_child(dm_sp)

	var dem_btn := _make_compact_btn("Снести (+50%)", "", Vector2(96, 24), Color(0.28, 0.08, 0.09, 0.95), 10, false, false)
	dem_btn.tooltip_text = "Уничтожить постройку и вернуть 50% затраченных ресурсов"
	dem_btn.pressed.connect(func() -> void:
		if bkind == 0 and (_demolish_confirm_bid != bid or _demolish_confirm_timer <= 0.0):
			_demolish_confirm_bid = bid
			_demolish_confirm_timer = 3.5
			push_toast("Нажмите «Снести» ещё раз, чтобы разрушить Главную усадьбу!", Color(1.0, 0.42, 0.34), 3.5)
			_play_click()
			return
		_demolish_confirm_bid = -1
		_demolish_confirm_timer = 0.0
		_cmd_demolish_building(bid)
		_play_click()
	)
	ctrl_bar.add_child(dem_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cmd_host.add_child(scroll)

	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 7)
	scroll.add_child(stack)

	# --- Section 0: ГАРНИЗОН (Individual unit portrait icons — click ANY icon to release THAT single unit!) ---
	if has_garrison and not gar_units_arr.is_empty():
		var gar_hdr := Label.new()
		gar_hdr.text = "ГАРНИЗОН · %d / %d (клик по иконке — выпустить бойца)" % [gar_units_arr.size(), maxi(gar_cap, gar_units_arr.size())]
		JapaneseUiTheme.style_ui_bold_label(gar_hdr, 10, Color(0.72, 0.95, 0.78, 0.94))
		stack.add_child(gar_hdr)

		var gar_grid := HFlowContainer.new()
		gar_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gar_grid.add_theme_constant_override("h_separation", 4)
		gar_grid.add_theme_constant_override("v_separation", 4)
		stack.add_child(gar_grid)

		for gu_v in gar_units_arr:
			if not (gu_v is Dictionary):
				continue
			var gu: Dictionary = gu_v as Dictionary
			var gu_id: int = int(gu.get("id", -1))
			var gu_kind: int = int(gu.get("kind", 0))
			var gu_hp: int = int(round(float(gu.get("hp", 1.0))))
			var gu_mhp: int = maxi(1, int(round(float(gu.get("max_hp", 1.0)))))
			var gu_meta: Dictionary = world.units_meta[gu_kind] if (world != null and gu_kind >= 0 and gu_kind < world.units_meta.size()) else {}
			var gu_icon: String = str(gu_meta.get("icon_path", "icons/unit_villager.png"))
			var gu_name: String = str(gu_meta.get("name", "Юнит"))
			var gu_btn := _make_cmd_art_tile(
				gu_icon, "", 46.0, Color(0.11, 0.14, 0.16, 0.96),
				{
					"title": "%s (%d/%d HP)" % [gu_name, gu_hp, gu_mhp],
					"icon": gu_icon,
					"body": "ЛКМ — выпустить только этого бойца из постройки.",
				},
				false
			)
			var cap_gu_id: int = gu_id
			gu_btn.pressed.connect(func() -> void:
				_cmd_ungarrison_unit(bid, cap_gu_id)
				_play_click()
			)
			gar_grid.add_child(gu_btn)

	# --- Section 1: ОБУЧЕНИЕ (Trainable Units with colored cost pills, pop & hotkeys [1..4] + Gilded Commander Card!) ---
	var bkey_cmd: String = str(bmeta.get("key", "")).to_lower()
	var cmd_unit_key: String = ""
	if bkey_cmd == "dojo" or bkind == 6:
		cmd_unit_key = "samurai" if (cur_age >= 2 or is_training) else "ashigaru"
	elif bkey_cmd == "archery" or bkind == 7:
		cmd_unit_key = "yumi"
	elif bkey_cmd == "stable" or bkind == 8:
		cmd_unit_key = "cavalry"
	elif bkey_cmd == "castle" or bkind == 10:
		cmd_unit_key = "daimyo"
	var cmd_meta: Dictionary = _find_unit_meta_by_key(cmd_unit_key) if not cmd_unit_key.is_empty() else {}
	var show_cmd_card: bool = not cmd_meta.is_empty()

	var hero_cap_cnt: int = _count_local_heroes_total() if bkind == 16 else 0
	if not visible_units.is_empty() or show_cmd_card:
		var t_hdr := Label.new()
		t_hdr.text = ("ГЕРОИ КЛАНА · %d / 2" % hero_cap_cnt) if bkind == 16 else "ОБУЧЕНИЕ"
		t_hdr.add_theme_font_size_override("font_size", 10)
		t_hdr.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		stack.add_child(t_hdr)

		var total_cards: int = visible_units.size() + (1 if show_cmd_card else 0)
		var u_grid := GridContainer.new()
		u_grid.columns = 4 if total_cards >= 4 else maxi(2, total_cards)
		u_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		u_grid.add_theme_constant_override("h_separation", 8)
		u_grid.add_theme_constant_override("v_separation", 6)
		stack.add_child(u_grid)

		_active_train_bid = bid
		var demon_oni_val: float = maxf(0.0, -float(lp.get("alignment", 0.0)))
		var demon_cap_val: int = int(lp.get("demon_cap", 0))
		var has_oni_plus2: bool = (demon_oni_val > 500.0) or (demon_cap_val >= 20)
		for ui in range(visible_units.size()):
			var entry: Dictionary = visible_units[ui]
			var ukey: String = str(entry["key"])
			var umeta: Dictionary = entry["meta"]
			var uname: String = Loc.meta_name(umeta)
			if uname.is_empty():
				uname = ukey
			var age_req: int = int(umeta.get("age_req", 1))
			var hero_dup_locked: bool = (bkind == 16 and _has_local_hero_kind(ukey))
			var hero_cap_locked: bool = (bkind == 16 and hero_cap_cnt >= 2)
			var age_locked: bool = (not is_training) and (cur_age < age_req)
			var locked: bool = age_locked or hero_cap_locked or hero_dup_locked
			var lock_txt: String = ""
			if age_locked:
				lock_txt = Loc.t("Эпоха %s", "Age %s") % str(AGE_META[clampi(age_req, 1, 4)]["roman"])
			elif hero_dup_locked:
				lock_txt = Loc.t("Уже призван", "Summoned")
			elif hero_cap_locked:
				lock_txt = Loc.t("Лимит 2/2", "Cap 2/2")
			var hk: String = "[%d]" % (ui + 1) if ui < 4 else ""
			var is_demon_u: bool = ukey.begins_with("demon_")
			if ui < 4:
				_active_train_keys.append(ukey)

			var tile_accent: Color = Color(0.20, 0.095, 0.085, 0.96) if (is_demon_u and has_oni_plus2) else Color(0.09, 0.14, 0.13, 0.94)
			var ubtn := _make_cmd_tile(uname, lock_txt, str(umeta.get("icon_path", "")), Vector2(174, 56), tile_accent, locked, is_demon_u and has_oni_plus2 and not locked, COL_MUTED, umeta, true, hk)
			if is_demon_u and has_oni_plus2 and not locked:
				var p2_lbl := Label.new()
				p2_lbl.text = "+2"
				p2_lbl.anchor_left = 1.0
				p2_lbl.anchor_right = 1.0
				p2_lbl.anchor_top = 0.0
				p2_lbl.anchor_bottom = 0.0
				p2_lbl.offset_left = -48.0
				p2_lbl.offset_right = -21.0
				p2_lbl.offset_top = 2.0
				p2_lbl.offset_bottom = 17.0
				p2_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				JapaneseUiTheme.style_ui_bold_label(p2_lbl, 11, COL_GOLD_BRIGHT, true)
				p2_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ubtn.add_child(p2_lbl)
			var u_body: String = Loc.meta_desc(umeta).strip_edges()
			var u_strong_vs: String = _format_unit_strong_vs(umeta)
			if not u_strong_vs.is_empty():
				u_body = (u_body + "\n" + u_strong_vs) if not u_body.is_empty() else u_strong_vs
			var u_sub: String = Loc.t("Эпоха %s", "Age %s") % str(AGE_META[clampi(age_req, 1, 4)]["roman"])
			if is_demon_u:
				u_sub = (u_sub + Loc.t(" · макс. 5 +2", " · max 5 +2")) if has_oni_plus2 else (u_sub + Loc.t(" · макс. 5 вида", " · max 5/type"))
				u_body += "\n" + Loc.t("Учитывается в лимите армии демонов Они (15 базово / по 5 вида; +2 к лимиту каждого вида (5 → 7), если карма Они выше 500).", "Counts toward the Oni Demon army cap (15 base / 5 per type; +2 cap per type (5 → 7) when Oni Karma exceeds 500).")
			var u_tip := {
				"title": uname,
				"hotkey": str(ui + 1) if ui < 4 else "",
				"costs": umeta,
				"pop": int(umeta.get("pop_cost", 1)),
				"subtitle": u_sub,
				"body": u_body,
			}
			if hero_dup_locked:
				u_tip["status"] = Loc.t("Этот герой уже призван — второй герой клана должен быть другим!", "This hero is already summoned — your second clan hero must be a different hero!")
				u_tip["status_col"] = Color(0.95, 0.56, 0.44)
			elif hero_cap_locked:
				u_tip["status"] = Loc.t("Лимит героев клана: 2 / 2 разных героя (слот освободится после гибели героя)", "Clan hero cap: 2 / 2 distinct heroes (a slot opens if a hero falls)")
				u_tip["status_col"] = Color(0.95, 0.56, 0.44)
			elif age_locked:
				u_tip["status"] = "Требуется: %s" % lock_txt
				u_tip["status_col"] = Color(0.95, 0.56, 0.44)
			elif is_demon_u and has_oni_plus2:
				u_tip["status"] = "+2 (Они > 500) · макс. 5 +2 каждого вида"
				u_tip["status_col"] = COL_GOLD_BRIGHT
			_bind_smart_tooltip(ubtn, u_tip)
			var cap_uk: String = ukey
			ubtn.pressed.connect(func() -> void:
				_cmd_train(bid, cap_uk)
				_play_click()
			)
			u_grid.add_child(ubtn)

		if show_cmd_card:
			var has_cmd_now: bool = bool(lp.get("has_commander", false))
			var cmd_cd_now: float = float(lp.get("commander_cd", 0.0))
			var cbtn := _make_commander_building_tile(bid, cmd_unit_key, cmd_meta, has_cmd_now, cmd_cd_now)
			u_grid.add_child(cbtn)
			_btn_commander = cbtn
			_update_commander_building_btn_live(lp)

	# --- Section 2: ТЕХНОЛОГИИ / ЭПОХА (and Live Dynamic Market Trade!) ---
	var tech_list: Array = bmeta.get("researchable_techs", [])
	var has_age_up: bool = (bkind == 0 and cur_age < 4)
	var is_market: bool = (bkind == 11)
	if is_market:
		# Prominent Gilded Market Commission Banner (live 30% / 15% Guilds / 0% Era IV Free Trade!)
		_market_fee_banner = PanelContainer.new()
		_market_fee_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_market_fee_banner.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.145, 0.110, 0.070, 0.96), COL_GOLD_LINE, 6, 1, 10, 4))
		stack.add_child(_market_fee_banner)

		var fee_hb := HBoxContainer.new()
		fee_hb.add_theme_constant_override("separation", 8)
		_market_fee_banner.add_child(fee_hb)

		var fee_seal := Label.new()
		fee_seal.text = "市"
		var kf_m := JapaneseUiTheme.get_kanji_font()
		if kf_m != null:
			fee_seal.add_theme_font_override("font", kf_m)
		fee_seal.add_theme_font_size_override("font_size", 13)
		fee_seal.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		fee_hb.add_child(fee_seal)

		_market_fee_lbl = Label.new()
		_market_fee_lbl.text = "Комиссия рынка: 30%"
		_market_fee_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		JapaneseUiTheme.style_ui_bold_label(_market_fee_lbl, 12, COL_GOLD_BRIGHT)
		fee_hb.add_child(_market_fee_lbl)

		var m_hint := Label.new()
		m_hint.text = "Курсы живые · 100 ед."
		m_hint.add_theme_font_size_override("font_size", 10)
		m_hint.add_theme_color_override("font_color", COL_MUTED)
		fee_hb.add_child(m_hint)

		# 3x2 Live Buy / Sell Grid (Row 1: Buy Wood/Rice/Stone | Row 2: Sell Wood/Rice/Stone)
		var m_grid := GridContainer.new()
		m_grid.columns = 3
		m_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_grid.add_theme_constant_override("h_separation", 6)
		m_grid.add_theme_constant_override("v_separation", 5)
		stack.add_child(m_grid)

		var trade_specs := [
			{ "k": "wood",  "name": "Дерево", "icon": "ico_res_wood.png" },
			{ "k": "food",  "name": "Рис",    "icon": "ico_res_rice.png" },
			{ "k": "stone", "name": "Камень", "icon": "ico_res_stone.png" },
		]
		for ts in trade_specs:
			var rk: String = str(ts["k"])
			var rl: String = str(ts["name"])
			var ric: String = str(ts["icon"])
			var buy_b := _make_cmd_tile("Купить %s" % rl, "+100 за 130з", ric, Vector2(148.0, 48.0), Color(0.095, 0.175, 0.125, 0.96), false, false, COL_GOLD_BRIGHT)
			var cap_rk_b: String = rk
			buy_b.pressed.connect(func() -> void:
				_cmd_trade(cap_rk_b, true)
				_play_click()
			)
			m_grid.add_child(buy_b)
			_market_buy_btns[rk] = buy_b
			if buy_b.has_meta("_sub_lbl"):
				_market_buy_sub_lbls[rk] = buy_b.get_meta("_sub_lbl") as Label

		for ts in trade_specs:
			var rk: String = str(ts["k"])
			var rl: String = str(ts["name"])
			var ric: String = str(ts["icon"])
			var sell_b := _make_cmd_tile("Продать %s" % rl, "−100 → +70з", ric, Vector2(148.0, 48.0), Color(0.205, 0.135, 0.075, 0.96), false, false, COL_RES_GOLD)
			var cap_rk_s: String = rk
			sell_b.pressed.connect(func() -> void:
				_cmd_trade(cap_rk_s, false)
				_play_click()
			)
			m_grid.add_child(sell_b)
			_market_sell_btns[rk] = sell_b
			if sell_b.has_meta("_sub_lbl"):
				_market_sell_sub_lbls[rk] = sell_b.get_meta("_sub_lbl") as Label

		_market_tribute_box = VBoxContainer.new()
		_market_tribute_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_market_tribute_box.add_theme_constant_override("separation", 5)
		stack.add_child(_market_tribute_box)
		_market_tribute_sig = ""

		_update_market_ui_live(lp)

	if has_age_up or not tech_list.is_empty():
		var a_hdr := Label.new()
		a_hdr.text = "Технологии и эпоха" if has_age_up else "Технологии"
		a_hdr.add_theme_font_size_override("font_size", 11)
		a_hdr.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		stack.add_child(a_hdr)

		var a_grid := GridContainer.new()
		a_grid.columns = 4 if (tech_list.size() + (1 if has_age_up else 0)) >= 4 else 3
		a_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a_grid.add_theme_constant_override("h_separation", 6)
		a_grid.add_theme_constant_override("v_separation", 5)
		stack.add_child(a_grid)

		if has_age_up:
			var next_age: int = cur_age + 1
			var next_age_name: String = Loc.meta_name(AGE_META[next_age])
			var age_btn := _make_cmd_tile(
				Loc.t("Эпоха %s · %s", "Age %s · %s") % [str(AGE_META[next_age]["roman"]), next_age_name],
				Loc.t("Переход в новую эпоху", "Advance to next era"),
				str(AGE_META[next_age]["icon"]),
				Vector2(168, 54),
				Color(0.24, 0.18, 0.07, 0.95),
				false,
				false,
				COL_GOLD_BRIGHT
			)
			age_btn.tooltip_text = Loc.t("Переход в эпоху %s (%s)", "Advance to %s Age (%s)") % [next_age_name, AGE_META[next_age]["kanji"]]
			age_btn.pressed.connect(func() -> void:
				_cmd_age_up(bid)
				_play_click()
			)
			a_grid.add_child(age_btn)

		for raw_tk in tech_list:
			var tkey: String = str(raw_tk)
			var tmeta := _find_tech_meta_by_key(tkey)
			if tmeta.is_empty():
				continue
			var tname: String = Loc.meta_name(tmeta)
			if tname.is_empty():
				tname = tkey
			var age_req: int = int(tmeta.get("age_req", 1))
			var locked: bool = (not is_training) and (cur_age < age_req)
			var lock_txt: String = (Loc.t("Эпоха %s", "Age %s") % str(AGE_META[clampi(age_req, 1, 4)]["roman"])) if locked else ""
			var tbtn := _make_cmd_tile(tname, lock_txt, str(tmeta.get("icon_path", "")), Vector2(168, 52), Color(0.12, 0.10, 0.18, 0.94), locked, false, COL_MUTED, tmeta, false)
			var t_tip := {
				"title": tname,
				"costs": tmeta,
				"subtitle": Loc.t("Эпоха %s", "Age %s") % str(AGE_META[clampi(age_req, 1, 4)]["roman"]),
				"body": Loc.meta_desc(tmeta),
			}
			if locked:
				t_tip["status"] = Loc.t("Требуется: %s", "Requires: %s") % lock_txt
				t_tip["status_col"] = Color(0.95, 0.56, 0.44)
			_bind_smart_tooltip(tbtn, t_tip)
			var cap_tk: String = tkey
			tbtn.pressed.connect(func() -> void:
				_cmd_research(bid, cap_tk)
				_play_click()
			)
			a_grid.add_child(tbtn)


func _update_market_ui_live(lp: Dictionary) -> void:
	if _market_fee_lbl == null or not is_instance_valid(_market_fee_lbl):
		return
	var snap: Dictionary = world.latest_snapshot if world != null else {}
	var cur_age: int = int(lp.get("age", 1))
	var default_fee: float = 0.0 if cur_age >= 4 else 30.0
	var fee_pct: float = float(lp.get("market_fee_pct", snap.get("market_fee_pct", default_fee)))

	var buy_wood: int = int(lp.get("market_buy_wood", snap.get("market_buy_wood", int(round(100.0 * (1.0 + fee_pct * 0.01))))))
	var sell_wood: int = int(lp.get("market_sell_wood", snap.get("market_sell_wood", int(round(100.0 * (1.0 - fee_pct * 0.01))))))
	var buy_food: int = int(lp.get("market_buy_food", snap.get("market_buy_food", int(round(100.0 * (1.0 + fee_pct * 0.01))))))
	var sell_food: int = int(lp.get("market_sell_food", snap.get("market_sell_food", int(round(100.0 * (1.0 - fee_pct * 0.01))))))
	var buy_stone: int = int(lp.get("market_buy_stone", snap.get("market_buy_stone", int(round(130.0 * (1.0 + fee_pct * 0.01))))))
	var sell_stone: int = int(lp.get("market_sell_stone", snap.get("market_sell_stone", int(round(130.0 * (1.0 - fee_pct * 0.01))))))

	var is_free_trade: bool = (fee_pct <= 0.1)
	if is_free_trade:
		_market_fee_lbl.text = "Комиссия рынка: 0% · Свободная торговля (Эпоха IV)"
		_market_fee_lbl.add_theme_color_override("font_color", Color(0.58, 0.98, 0.68))
		if _market_fee_banner != null and is_instance_valid(_market_fee_banner):
			_market_fee_banner.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.085, 0.165, 0.118, 0.96), Color(0.58, 0.96, 0.68, 0.90), 6, 1, 10, 4))
	elif fee_pct <= 16.0:
		_market_fee_lbl.text = "Комиссия рынка: %d%% (Гильдии Дза)" % int(round(fee_pct))
		_market_fee_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		if _market_fee_banner != null and is_instance_valid(_market_fee_banner):
			_market_fee_banner.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.145, 0.115, 0.072, 0.96), COL_GOLD_BRIGHT, 6, 1, 10, 4))
	else:
		_market_fee_lbl.text = "Комиссия рынка: %d%%" % int(round(fee_pct))
		_market_fee_lbl.add_theme_color_override("font_color", Color(0.95, 0.80, 0.48))
		if _market_fee_banner != null and is_instance_valid(_market_fee_banner):
			_market_fee_banner.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.145, 0.110, 0.070, 0.96), COL_GOLD_LINE, 6, 1, 10, 4))

	var live_prices := {
		"wood":  { "buy": buy_wood,  "sell": sell_wood,  "name": "Дерево", "price": float(lp.get("market_wood_price", snap.get("market_wood_price", 100.0))) },
		"food":  { "buy": buy_food,  "sell": sell_food,  "name": "Рис",    "price": float(lp.get("market_food_price", snap.get("market_food_price", 100.0))) },
		"stone": { "buy": buy_stone, "sell": sell_stone, "name": "Камень", "price": float(lp.get("market_stone_price", snap.get("market_stone_price", 130.0))) },
	}
	var cur_gold: float = float(lp.get("gold", 0.0))
	var cur_res_map := {
		"wood": float(lp.get("wood", 0.0)),
		"food": float(lp.get("food", 0.0)),
		"stone": float(lp.get("stone", 0.0)),
	}
	for rk in ["wood", "food", "stone"]:
		var pd: Dictionary = live_prices[rk]
		var bp: int = int(pd["buy"])
		var sp: int = int(pd["sell"])
		var rname: String = str(pd["name"])
		var base_p: float = float(pd["price"])
		var blbl: Label = _market_buy_sub_lbls.get(rk, null) as Label
		if blbl != null and is_instance_valid(blbl):
			blbl.text = "+100 за %dз" % bp
			blbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT if cur_gold >= float(bp) else Color(0.88, 0.48, 0.42))
		var slbl: Label = _market_sell_sub_lbls.get(rk, null) as Label
		if slbl != null and is_instance_valid(slbl):
			slbl.text = "−100 → +%dз" % sp
			slbl.add_theme_color_override("font_color", COL_RES_GOLD if float(cur_res_map[rk]) >= 100.0 else Color(0.75, 0.65, 0.55))
		var bbtn: Button = _market_buy_btns.get(rk, null) as Button
		if bbtn != null and is_instance_valid(bbtn):
			_bind_smart_tooltip(bbtn, {
				"title": "Купить 100 %s" % rname,
				"kanji": "買",
				"body": "Заплатить %d золота за +100 ед. ресурса.\nБазовый курс: %.0fз · Комиссия: %d%%.\nПокупка повышает рыночную цену ресурса." % [bp, base_p, int(round(fee_pct))],
			})
		var sbtn: Button = _market_sell_btns.get(rk, null) as Button
		if sbtn != null and is_instance_valid(sbtn):
			_bind_smart_tooltip(sbtn, {
				"title": "Продать 100 %s" % rname,
				"kanji": "売",
				"body": "Продать 100 ед. ресурса и получить +%d золота.\nБазовый курс: %.0fз · Комиссия: %d%%.\nПродажа снижает рыночную цену ресурса." % [sp, base_p, int(round(fee_pct))],
			})
	_update_market_tribute_ui_live(lp)


func _build_cmd_idle_macro_deck() -> void:
	var hdr_row := HBoxContainer.new()
	_cmd_host.add_child(hdr_row)

	var hdr := Label.new()
	hdr.text = "Управление кланом"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(hdr, 14, COL_GOLD_BRIGHT, false)
	hdr_row.add_child(hdr)

	var khint := Label.new()
	khint.text = "WASD — камера  ·  QE — поворот"
	khint.add_theme_font_size_override("font_size", 12)
	khint.add_theme_color_override("font_color", COL_MUTED)
	hdr_row.add_child(khint)

	# 4 Richly Illustrated Vertical Woodblock Portrait Cards side-by-side (ZERO dead empty dark void!)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_cmd_host.add_child(grid)

	var idle_v_btn := _make_portrait_action_card(
		"Крестьяне", "Все заняты", "icons/unit_villager.png",
		Color(0.125, 0.112, 0.135, 0.96), COL_MUTED, ".", COL_GOLD_LINE
	)
	idle_v_btn.tooltip_text = "Найти и выбрать свободного крестьянина [.]"
	idle_v_btn.pressed.connect(func() -> void:
		_macro_select_idle_villager()
	)
	grid.add_child(idle_v_btn)
	_idle_vill_sub_lbl = _find_tile_subtitle_label(idle_v_btn)

	var army_btn := _make_portrait_action_card(
		"Вся армия", "В строю: 0", "icons/unit_samurai.png",
		Color(0.175, 0.105, 0.118, 0.96), COL_IVORY, ",", COL_VERMILION
	)
	army_btn.tooltip_text = "Выбрать все боевые отряды клана [,]"
	army_btn.pressed.connect(func() -> void:
		_macro_select_all_military()
	)
	grid.add_child(army_btn)
	_army_sub_lbl = _find_tile_subtitle_label(army_btn)

	var home_b := _make_portrait_action_card(
		"Усадьба", "Центр клана", "icons/bldg_jp_tc.png",
		Color(0.115, 0.125, 0.145, 0.96), COL_IVORY, "H", COL_GOLD_LINE
	)
	home_b.tooltip_text = "Перейти к Главной усадьбе [H]"
	home_b.pressed.connect(func() -> void:
		_macro_jump_to_town_center()
	)
	grid.add_child(home_b)

	var hero_b := _make_portrait_action_card(
		"Герой клана", "Поиск / Алтарь", "icons/unit_hero_shiro.png",
		Color(0.175, 0.135, 0.075, 0.96), COL_GOLD_BRIGHT, "F4", COL_GOLD_BRIGHT
	)
	_bind_smart_tooltip(hero_b, {
		"title": "Герой клана",
		"kanji": "英雄",
		"hotkey": "F4",
		"icon": "ic_dmg.png",
		"body": "Выбрать и перенести камеру к легендарному Герою клана (или к Алтарю Героев для призыва).",
	})
	hero_b.pressed.connect(func() -> void:
		_macro_jump_to_hero()
	)
	grid.add_child(hero_b)

	_update_idle_macro_counts()


func _find_tile_subtitle_label(tile_btn: Button) -> Label:
	if tile_btn.has_meta("_sub_lbl"):
		var meta_lbl: Variant = tile_btn.get_meta("_sub_lbl")
		if meta_lbl is Label:
			return meta_lbl as Label
	for ch in tile_btn.get_children():
		if ch is HBoxContainer:
			for sub in ch.get_children():
				if sub is VBoxContainer and sub.get_child_count() >= 2:
					var cand := sub.get_child(1)
					if cand is Label:
						return cand as Label
	return null


func _update_idle_macro_counts() -> void:
	if world == null:
		return
	var idle_vills := _get_local_idle_villager_ids()
	var mil_ids := _get_local_military_ids()
	if _idle_vill_sub_lbl != null:
		if idle_vills.is_empty():
			_idle_vill_sub_lbl.text = "Все заняты"
			_idle_vill_sub_lbl.add_theme_color_override("font_color", COL_MUTED)
		else:
			_idle_vill_sub_lbl.text = "Свободно: %d" % idle_vills.size()
			_idle_vill_sub_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	if _army_sub_lbl != null:
		if mil_ids.is_empty():
			_army_sub_lbl.text = "Нет отрядов"
			_army_sub_lbl.add_theme_color_override("font_color", COL_MUTED)
		else:
			_army_sub_lbl.text = "В строю: %d" % mil_ids.size()
			_army_sub_lbl.add_theme_color_override("font_color", COL_IVORY)


func _build_cmd_enemy_notice(title: String, hint: String) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	_cmd_host.add_child(vb)

	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", COL_ONI)
	vb.add_child(t)

	var h := Label.new()
	h.text = hint
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_theme_font_size_override("font_size", 12)
	h.add_theme_color_override("font_color", COL_IVORY)
	vb.add_child(h)


# =============================================================================
# 11. Tactical Orders, RTS Macro Tools & Targeting Helpers
# =============================================================================

func _start_attack_move_mode() -> void:
	_cancel_hud_target_mode()
	cam_input.input_mode = RtsCameraInput.InputMode.ATTACK_MOVE
	cam_input.mode_changed.emit("attack_move", "")


func _start_patrol_mode() -> void:
	cam_input.cancel_mode()
	_hud_target_mode = "patrol"
	_hud_target_bid = -1
	_mode_banner.visible = true
	_mode_lbl.text = "Патруль  ·  ЛКМ по точке назначения  ·  ПКМ / [Esc] — отмена"


func _start_rally_point_mode(bid: int) -> void:
	cam_input.cancel_mode()
	_hud_target_mode = "rally"
	_hud_target_bid = bid
	_mode_banner.visible = true
	_mode_lbl.text = "Точка сбора  ·  ЛКМ по земле  ·  ПКМ / [Esc] — отмена"


func _cancel_hud_target_mode() -> void:
	if _hud_target_mode.is_empty():
		return
	_hud_target_mode = ""
	_hud_target_bid = -1
	if cam_input != null and cam_input.input_mode == RtsCameraInput.InputMode.NORMAL:
		_mode_banner.visible = false


func _raycast_world_ground(screen_pos: Vector2) -> Vector3:
	if cam_input == null or cam_input.camera == null or world == null:
		return Vector3.ZERO
	var cam: Camera3D = cam_input.camera
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return cam_input.focus
	var t: float = clampf(-origin.y / dir.y, 0.5, 420.0)
	var p: Vector3 = origin + dir * t
	var h: float = world.sample_terrain_height(p.x, p.z)
	if absf(dir.y) > 0.01:
		var t2: float = (h - origin.y) / dir.y
		if t2 > 0.5 and t2 < 420.0:
			p = origin + dir * t2
			p.y = world.sample_terrain_height(p.x, p.z)
	var lim: float = world.world_size * 0.49
	p.x = clampf(p.x, -lim, lim)
	p.z = clampf(p.z, -lim, lim)
	return p


func _issue_stop_command() -> void:
	if world == null or world.selected_unit_ids.is_empty():
		return
	if _is_net_client():
		_cmd_stop(world.selected_unit_ids)
		return
	if world.sim_bridge == null:
		return
	if world.sim_bridge.has_method("CmdStop"):
		world.sim_bridge.CmdStop(world.selected_unit_ids)
		return
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		if not rec.is_empty():
			var pos: Vector3 = rec.get("target_pos", Vector3.ZERO)
			world.sim_bridge.CmdMove(PackedInt32Array([uid]), pos.x, pos.z, false, false)


func _issue_hold_position_command() -> void:
	if world == null or world.selected_unit_ids.is_empty():
		return
	_cmd_set_stance(world.selected_unit_ids, "stand_ground")
	for u in world.selected_unit_ids:
		_local_unit_stance[u] = 2
	_apply_active_row_highlight(_stance_btns, 2)
	_issue_stop_command()


func _issue_nearest_repair_command() -> void:
	if world == null or world.selected_unit_ids.is_empty():
		return
	var builders := PackedInt32Array()
	var sum_pos := Vector3.ZERO
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		if not rec.is_empty() and int(rec.get("kind", -1)) == 0 and int(rec.get("team", -1)) == world.local_team:
			builders.append(uid)
			sum_pos += rec.get("target_pos", Vector3.ZERO) as Vector3
	if builders.is_empty():
		return
	var center: Vector3 = sum_pos / float(builders.size())
	var best_bid: int = -1
	var best_d2: float = 1e12
	var bldgs := world.get_all_building_records()
	for bid_var in bldgs.keys():
		var bid: int = int(bid_var)
		var brec: Dictionary = bldgs[bid]
		if int(brec.get("team", -1)) != world.local_team:
			continue
		var hp: float = float(brec.get("hp", 1.0))
		var mhp: float = float(brec.get("max_hp", 1.0))
		var built: bool = (int(brec.get("flags", 0)) & 1) != 0
		if not built or hp < mhp * 0.995:
			var bp: Vector3 = brec.get("pos", Vector3.ZERO) as Vector3
			var d2: float = Vector2(bp.x - center.x, bp.z - center.z).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				best_bid = bid
	if best_bid >= 0:
		_cmd_repair(builders, best_bid)
	else:
		_mode_banner.visible = true
		_mode_lbl.text = "Все постройки клана целы · ПКМ по повреждённому зданию для ремонта"


func _get_local_idle_villager_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	if world == null:
		return out
	var snap: Dictionary = world.latest_snapshot
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	if ids.is_empty():
		return out
	var orders: PackedInt32Array = snap.get("unit_orders", PackedInt32Array())
	# Safety guard: if orders array is missing/unavailable, NEVER falsely mark all villagers idle!
	if orders.is_empty() or orders.size() != ids.size():
		return out
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	var anims: PackedInt32Array = snap.get("unit_anims", PackedInt32Array())
	var has_anims: bool = (anims.size() == ids.size())
	for i in range(ids.size()):
		if teams[i] != world.local_team or kinds[i] != 0 or hps[i] <= 0.0:
			continue
		if (flags[i] & 1) != 0: # Garrisoned
			continue
		if orders[i] != 0: # OrderKind.Idle == 0
			continue
		if has_anims and anims[i] != 0: # Actively moving/chopping/mining/foraging/butchering/building/carrying/attacking!
			continue
		out.append(ids[i])
	return out


func _get_local_military_ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	if world == null:
		return out
	var snap: Dictionary = world.latest_snapshot
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	for i in range(ids.size()):
		if teams[i] != world.local_team or kinds[i] == 0 or hps[i] <= 0.0:
			continue
		if (flags[i] & 1) != 0: # Garrisoned
			continue
		out.append(ids[i])
	return out


func _macro_select_idle_villager() -> void:
	if world == null or cam_input == null:
		return
	var vills := _get_local_idle_villager_ids()
	if vills.is_empty():
		# Fallback: cycle any alive local villager
		var snap: Dictionary = world.latest_snapshot
		var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
		var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
		var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
		var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
		var flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
		for i in range(ids.size()):
			if teams[i] == world.local_team and kinds[i] == 0 and hps[i] > 0.0 and (flags[i] & 1) == 0:
				vills.append(ids[i])
	if vills.is_empty():
		return
	_idle_vill_cursor = _idle_vill_cursor % vills.size()
	var pick_id: int = vills[_idle_vill_cursor]
	_idle_vill_cursor = (_idle_vill_cursor + 1) % vills.size()
	world.set_selection(PackedInt32Array([pick_id]), -1)
	var rec := world.get_unit_record(pick_id)
	if not rec.is_empty():
		cam_input.jump_to_world(rec.get("target_pos", world.get_local_base_position()) as Vector3)
	_play_click()


func _macro_select_all_military() -> void:
	if world == null or cam_input == null:
		return
	var mil := _get_local_military_ids()
	if mil.is_empty():
		return
	world.set_selection(mil, -1)
	var sum_pos := Vector3.ZERO
	var cnt: int = 0
	for uid in mil:
		var rec := world.get_unit_record(uid)
		if not rec.is_empty():
			sum_pos += rec.get("target_pos", Vector3.ZERO) as Vector3
			cnt += 1
	if cnt > 0:
		cam_input.jump_to_world(sum_pos / float(cnt))
	_play_click()


func _macro_jump_to_town_center() -> void:
	if world == null or cam_input == null:
		return
	var bldgs := world.get_all_building_records()
	for bid_var in bldgs.keys():
		var bid: int = int(bid_var)
		var brec: Dictionary = bldgs[bid]
		if int(brec.get("team", -1)) == world.local_team and int(brec.get("kind", -1)) == 0:
			world.set_selection(PackedInt32Array(), bid)
			cam_input.jump_to_world(brec.get("pos", world.get_local_base_position()) as Vector3)
			_play_click()
			return
	cam_input.jump_to_world(world.get_local_base_position())
	_play_click()


func _get_local_hero_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world == null:
		return out
	var snap: Dictionary = world.latest_snapshot
	if snap.is_empty():
		return out
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var mhps: PackedFloat32Array = snap.get("unit_max_hp", PackedFloat32Array())
	var lvls: PackedInt32Array = snap.get("unit_hero_levels", PackedInt32Array())
	var manas: PackedFloat32Array = snap.get("unit_hero_mana", PackedFloat32Array())
	var mmanas: PackedFloat32Array = snap.get("unit_hero_max_mana", PackedFloat32Array())
	var pos_arr: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	for i in range(ids.size()):
		if teams[i] != world.local_team or hps[i] <= 0.0:
			continue
		var k: int = kinds[i]
		if k != 15 and k != 16 and k != 17 and k != 22 and k != 30 and k != 31:
			continue
		out.append({
			"id": ids[i],
			"kind": k,
			"hp": hps[i],
			"max_hp": maxf(1.0, mhps[i] if i < mhps.size() else 100.0),
			"lvl": lvls[i] if i < lvls.size() else 1,
			"mana": manas[i] if i < manas.size() else 0.0,
			"max_mana": maxf(1.0, mmanas[i] if i < mmanas.size() else 100.0),
			"pos": pos_arr[i] if i < pos_arr.size() else world.get_local_base_position(),
		})
	return out


func _macro_jump_to_hero() -> void:
	if world == null or cam_input == null:
		return
	var heroes := _get_local_hero_entries()
	if not heroes.is_empty():
		_hero_cycle_cursor = _hero_cycle_cursor % heroes.size()
		var h: Dictionary = heroes[_hero_cycle_cursor]
		_hero_cycle_cursor = (_hero_cycle_cursor + 1) % heroes.size()
		var hid: int = int(h["id"])
		world.set_selection(PackedInt32Array([hid]), -1)
		cam_input.jump_to_world(h["pos"] as Vector3)
		_play_click()
		return
	# Fallback: jump to local Hero Altar if built so player can summon a Hero!
	var bldgs := world.get_all_building_records()
	for bid_var in bldgs.keys():
		var bid: int = int(bid_var)
		var brec: Dictionary = bldgs[bid]
		if int(brec.get("team", -1)) == world.local_team and int(brec.get("kind", -1)) == 16:
			world.set_selection(PackedInt32Array(), bid)
			cam_input.jump_to_world(brec.get("pos", world.get_local_base_position()) as Vector3)
			_play_click()
			return


func _refresh_hero_quick_strip() -> void:
	if _hero_quick_strip == null or world == null:
		return

	# 1. Live Idle Villager Counter Badge
	var idle_vills := _get_local_idle_villager_ids()
	var icount: int = idle_vills.size()
	if _quick_idle_badge != null and _quick_idle_badge_lbl != null:
		_quick_idle_badge.visible = icount > 0
		_quick_idle_badge_lbl.text = str(icount)
	if _quick_idle_btn != null:
		_quick_idle_btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if icount > 0 else Color(0.76, 0.74, 0.78, 0.84)

	# 2. Live Legendary Hero Medallions ([F4])
	if _quick_hero_host == null:
		return
	var heroes := _get_local_hero_entries()
	var sig_parts := PackedStringArray()
	for h in heroes:
		sig_parts.append("%d:%d" % [int(h["id"]), int(h["kind"])])
	var sig := ",".join(sig_parts)

	if sig != _quick_hero_sig:
		_quick_hero_sig = sig
		_quick_hero_cards.clear()
		for ch in _quick_hero_host.get_children():
			ch.queue_free()

		for h in heroes:
			var hid: int = int(h["id"])
			var kind: int = int(h["kind"])
			var meta: Dictionary = world.units_meta[kind] if kind >= 0 and kind < world.units_meta.size() else {}
			var hname: String = str(meta.get("name", "Герой")).split(" · ")[0]
			var hicon: String = str(meta.get("icon_path", "icons/unit_hero_shiro.png"))

			var btn := Button.new()
			btn.custom_minimum_size = Vector2(156.0, 52.0)
			btn.tooltip_text = "%s (Ур. %d) [F4]\nКлик — выбрать и перейти к Герою" % [str(meta.get("name", "Герой")), int(h["lvl"])]
			JapaneseUiTheme.apply_urushi_button(btn, Color(1.06, 0.98, 0.84), 6, 4, false, true)

			var hb := HBoxContainer.new()
			hb.set_anchors_preset(Control.PRESET_FULL_RECT)
			hb.offset_left = 7
			hb.offset_right = -7
			hb.offset_top = 4
			hb.offset_bottom = -4
			hb.add_theme_constant_override("separation", 7)
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(hb)

			var pbadge := _make_ink_icon_badge(hicon, 38.0, 30.0, COL_GOLD_BRIGHT, true)
			hb.add_child(pbadge["frame"])

			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vb.add_theme_constant_override("separation", 3)
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(vb)

			var top_r := HBoxContainer.new()
			top_r.add_theme_constant_override("separation", 4)
			top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(top_r)

			var nl := Label.new()
			nl.text = hname
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.clip_text = true
			nl.add_theme_font_size_override("font_size", 11)
			nl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_r.add_child(nl)

			var lvl_lbl := Label.new()
			lvl_lbl.text = "Ур.%d [F4]" % int(h["lvl"])
			lvl_lbl.add_theme_font_size_override("font_size", 9)
			lvl_lbl.add_theme_color_override("font_color", COL_HEADING)
			lvl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_r.add_child(lvl_lbl)

			var hp_bar := _make_progress_bar(Color(0.22, 0.78, 0.38, 0.96), COL_LACQUER_DEEP, 6.0, false)
			vb.add_child(hp_bar)
			var hp_fill := hp_bar.get_theme_stylebox("fill") as StyleBoxFlat

			var mp_bar := _make_progress_bar(COL_MANA, COL_LACQUER_DEEP, 5.0, false)
			vb.add_child(mp_bar)

			var cap_hid: int = hid
			btn.pressed.connect(func() -> void:
				world.set_selection(PackedInt32Array([cap_hid]), -1)
				var urec := world.get_unit_record(cap_hid)
				if not urec.is_empty():
					cam_input.jump_to_world(urec.get("target_pos", world.get_local_base_position()) as Vector3)
				_play_click()
			)
			_quick_hero_host.add_child(btn)
			_quick_hero_cards[hid] = {
				"btn": btn,
				"hp_bar": hp_bar,
				"hp_fill": hp_fill,
				"mp_bar": mp_bar,
				"lvl_lbl": lvl_lbl,
			}

	# Live-update HP, Mana, Level & active selection highlight
	for h in heroes:
		var hid: int = int(h["id"])
		if not _quick_hero_cards.has(hid):
			continue
		var card: Dictionary = _quick_hero_cards[hid]
		var hp_v: float = float(h["hp"])
		var mhp_v: float = float(h["max_hp"])
		var ratio: float = clampf(hp_v / mhp_v, 0.0, 1.0)
		var hp_b: ProgressBar = card["hp_bar"]
		hp_b.max_value = mhp_v
		hp_b.value = hp_v
		var hp_f: StyleBoxFlat = card["hp_fill"]
		if hp_f != null:
			hp_f.bg_color = Color(0.22, 0.78, 0.38) if ratio > 0.55 else (Color(0.88, 0.66, 0.20) if ratio > 0.28 else Color(0.88, 0.22, 0.20))
		var mp_b: ProgressBar = card["mp_bar"]
		mp_b.max_value = float(h["max_mana"])
		mp_b.value = float(h["mana"])
		(card["lvl_lbl"] as Label).text = "Ур.%d [F4]" % int(h["lvl"])
		var is_sel: bool = world.selected_unit_ids.has(hid)
		var hbtn: Button = card["btn"]
		hbtn.modulate = Color(1.12, 1.06, 0.94) if is_sel else Color.WHITE


func _poll_calligraphy_banner_events(lp: Dictionary, age: int, brush_cds: Array) -> void:
	if _calligraphy_banner == null or lp.is_empty():
		return
	var align: float = clampf(float(lp.get("alignment", 0.0)), -500.0, 500.0)
	var k_val: float = clampf(float(lp.get("kitsune_karma", maxf(0.0, align))), 0.0, 500.0)
	var o_val: float = clampf(float(lp.get("oni_karma", maxf(0.0, -align))), 0.0, 500.0)
	var k_tier: int = int(floor(k_val / 100.0))
	var o_tier: int = int(floor(o_val / 100.0))

	if not _banner_initialized:
		_banner_initialized = true
		_prev_age = age
		_prev_kitsune_tier = k_tier
		_prev_oni_tier = o_tier
		for i in range(mini(4, brush_cds.size())):
			_prev_brush_cds[i] = float(brush_cds[i])

		var civ_key: String = str(lp.get("civ", "oda"))
		var cmeta := _find_civ_meta_by_key(civ_key)
		var cname: String = str(cmeta.get("name", "Клан Сэнгоку"))
		var ckanji: String = str(cmeta.get("kanji", "戦国"))
		if _is_training_mode():
			_calligraphy_banner.show_callout(
				"稽古",
				"ТРЕНИРОВКА · ПЕСОЧНИЦА",
				"%s (%s) · Испытайте отряды, героев и Кисть Аматэрасу" % [cname, ckanji],
				COL_GOLD_BRIGHT,
				1.35,
				false
			)
		else:
			_calligraphy_banner.show_callout(
				"開戦",
				"В БОЙ! · %s" % cname.to_upper(),
				"%s · Да хранят Ками знамя вашего клана" % ckanji,
				Color(1.0, 0.84, 0.42),
				1.35,
				false
			)
		return

	# 1. Age Up Callout (平安 / 鎌倉 / 戦国)
	if age > _prev_age:
		_prev_age = age
		var am: Dictionary = AGE_META[clampi(age, 1, 4)]
		_calligraphy_banner.show_callout(
			str(am["kanji"]),
			"ЭПОХА %s (%s)" % [str(am["name"]).to_upper(), str(am["roman"])],
			"Ваш клан вступил в новую эпоху Сэнгоку!",
			COL_GOLD_BRIGHT,
			2.1,
			true
		)
	else:
		_prev_age = age

	# 2. Celestial Brush Casts (桜花 / 迅雷 / 疾風 / 日輪)
	var brush_specs := [
		{ "kanji": "桜花", "title": "ЦВЕТЕНИЕ САКУРЫ",   "sub": "Лепестки Аматэрасу исцеляют союзников",           "col": Color(1.0, 0.68, 0.82) },
		{ "kanji": "迅雷", "title": "НЕБЕСНАЯ ГРОЗА",    "sub": "Молния Ками обрушивается на врагов",              "col": Color(1.0, 0.86, 0.36) },
		{ "kanji": "疾風", "title": "ВИХРЬ АМАТЭРАСУ",   "sub": "Поток ветра ускоряет воинов клана",               "col": COL_SPIRIT },
		{ "kanji": "日輪", "title": "РАССВЕТ АМАТЭРАСУ", "sub": "Солнечный свет рассеивает тьму и исцеляет клан", "col": Color(1.0, 0.722, 0.220) },
	]
	for i in range(mini(4, brush_cds.size())):
		var cd_now: float = float(brush_cds[i])
		if cd_now > 0.8 and _prev_brush_cds[i] <= 0.5:
			var bs: Dictionary = brush_specs[i]
			_calligraphy_banner.show_callout(
				str(bs["kanji"]),
				str(bs["title"]),
				str(bs["sub"]),
				bs["col"] as Color,
				1.7,
				false
			)
		_prev_brush_cds[i] = cd_now

	# 3. Karma Tier Unlocks (Кицунэ 狐 / Они 鬼)
	if k_tier > _prev_kitsune_tier:
		var k_sub: String = "+350 Золота, +15 к лимиту населения и 4 воина у усадьбы" if k_tier >= 5 else "Богиня Света одаряет ваш клан новой силой"
		_calligraphy_banner.show_callout(
			"狐",
			"БЛАГОДАТЬ КИЦУНЭ · %d" % (k_tier * 100),
			k_sub,
			COL_KITSUNE,
			2.2 if k_tier >= 5 else 1.9,
			false
		)
	_prev_kitsune_tier = k_tier

	if o_tier > _prev_oni_tier:
		var o_sub: String = "+350 Золота, лимит армии демонов 15→20 и 3 демона у усадьбы" if o_tier >= 5 else "Тёмная мощь демонов пробуждается на поле боя"
		_calligraphy_banner.show_callout(
			"鬼",
			"ПЕЧАТЬ ОНИ · %d" % (o_tier * 100),
			o_sub,
			COL_ONI,
			2.2 if o_tier >= 5 else 1.9,
			false
		)
	_prev_oni_tier = o_tier


# =============================================================================
# 12. Formatting, Metadata Lookup & Signal Handlers
# =============================================================================

func _is_training_mode() -> bool:
	var gs := get_node_or_null("/root/GameSettings")
	return gs != null and str(gs.get("mode")) == "training"


func _format_cost_tooltip(meta: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var w: int = int(meta.get("wood", 0))
	var f: int = int(meta.get("food", 0))
	var g: int = int(meta.get("gold", 0))
	var s: int = int(meta.get("stone", 0))
	if w > 0:
		parts.append("Дерево %d" % w)
	if f > 0:
		parts.append("Рис %d" % f)
	if g > 0:
		parts.append("Золото %d" % g)
	if s > 0:
		parts.append("Камень %d" % s)
	return " · ".join(parts) if not parts.is_empty() else "Без затрат"


func _get_unit_role_badge(kind: int, meta: Dictionary, team: int) -> String:
	if team != world.local_team:
		return Loc.t("Нейтральный отряд", "Neutral Squad") if team >= 5 else Loc.t("Вражеский отряд", "Enemy Squad")
	if kind == 0:
		return Loc.t("Экономика · Строитель", "Economy · Builder")
	if kind == 15:
		return Loc.t("Герой Алтаря · Пламя", "Altar Hero · Flame")
	if kind == 16:
		return Loc.t("Герой Алтаря · Солнце", "Altar Hero · Sun")
	if kind == 17:
		return Loc.t("Герой Алтаря · Небо", "Altar Hero · Sky")
	if kind == 30:
		return Loc.t("Герой Алтаря · Поток", "Altar Hero · Water")
	if kind == 31:
		return Loc.t("Герой Алтаря · Лёд", "Altar Hero · Frost")
	if kind == 32:
		return Loc.t("Осадная диверсия · Скрыт.", "Stealth Siege · Trojan")
	if kind in [18, 19, 20, 21]:
		return Loc.t("Демон Они · 鬼", "Oni Demon · 鬼")
	if kind in [22, 23]:
		return Loc.t("Призванный дух", "Summoned Spirit")
	var civ_only: String = str(meta.get("civ_only", ""))
	if not civ_only.is_empty():
		var cm := _find_civ_meta_by_key(civ_only)
		var cname_e: String = Loc.meta_name(cm)
		if cname_e.is_empty():
			cname_e = Loc.t("Клан", "Clan")
		return Loc.t("Элита · %s", "Elite · %s") % cname_e
	var age_rom: String = str(AGE_META[clampi(int(meta.get("age_req", 1)), 1, 4)]["roman"])
	if kind == 8:
		return Loc.t("Полководец · Эп. %s", "Warlord · Age %s") % age_rom
	if kind == 9:
		return Loc.t("Осада · Эп. %s", "Siege · Age %s") % age_rom
	if kind == 5:
		return Loc.t("Разведка · Скрытность", "Scout · Stealth")
	if kind == 6:
		return Loc.t("Монах · Исцеление", "Monk · Healing")
	if kind in [3, 7]:
		return Loc.t("Дальний бой · Эп. %s", "Ranged · Age %s") % age_rom
	if kind == 4:
		return Loc.t("Кавалерия · Эп. %s", "Cavalry · Age %s") % age_rom
	return Loc.t("Пехота · Эп. %s", "Infantry · Age %s") % age_rom


func _get_building_role_badge(bmeta: Dictionary, rec: Dictionary) -> String:
	if int(rec.get("team", -1)) != world.local_team:
		return Loc.t("Чужая постройка", "Foreign Building")
	var constructed: bool = (int(rec.get("flags", 0)) & 1) != 0
	if not constructed:
		var pct: int = clampi(int(round(float(rec.get("progress", 0.0)) * 100.0)), 0, 99)
		return Loc.t("Строительство · %d%%", "Constructing · %d%%") % pct
	var b_age: int = clampi(int(bmeta.get("age_req", 1)), 1, 4)
	if float(bmeta.get("required_oni_karma", 0.0)) > 0.0:
		return Loc.t("Храм Тьмы · Они", "Dark Temple · Oni")
	return Loc.t("Постройка клана · Эпоха %s", "Clan Building · Age %s") % str(AGE_META[b_age]["roman"])


const BONUS_TARGET_RU := [
	"Пехота", "Кавалерия", "Лучники", "Осада", "Крестьяне",
	"Герои", "Монахи", "Пороховые", "Демоны", "Постройки", "Асигару",
]
const BONUS_TARGET_EN := [
	"Infantry", "Cavalry", "Archers", "Siege", "Villagers",
	"Heroes", "Monks", "Gunpowder", "Demons", "Buildings", "Ashigaru",
]


func _format_unit_strong_vs(meta: Dictionary) -> String:
	if meta.is_empty():
		return ""
	var sv_text: String = str(meta.get("strong_vs_text", "")).strip_edges()
	if not sv_text.is_empty():
		var sv_loc: String = Loc.translate_text(sv_text)
		return sv_loc if sv_loc.begins_with("⚔") else ("⚔ " + sv_loc)
	var bvs: Variant = meta.get("bonus_vs", [])
	var targets := BONUS_TARGET_EN if Loc.is_en() else BONUS_TARGET_RU
	var prefix := Loc.t("⚔ Силён против: ", "⚔ Strong vs: ")
	if bvs is Array:
		var parts := PackedStringArray()
		var arr: Array = bvs as Array
		for i in range(mini(arr.size(), targets.size())):
			var entry: Variant = arr[i]
			if entry is Dictionary:
				var d: Dictionary = entry as Dictionary
				var label: String = Loc.translate_text(str(d.get("label", d.get("name", targets[i]))).strip_edges())
				var val: float = float(d.get("value", d.get("bonus", 0.0)))
				if val > 0.05 and not label.is_empty():
					parts.append("%s (+%.0f)" % [label, val])
			else:
				var val: float = float(entry)
				if val > 0.05:
					parts.append("%s (+%.0f)" % [targets[i], val])
		if not parts.is_empty():
			return prefix + ", ".join(parts)
	elif bvs is PackedFloat32Array:
		var parts_f := PackedStringArray()
		var arr_f: PackedFloat32Array = bvs as PackedFloat32Array
		for i in range(mini(arr_f.size(), targets.size())):
			var val_f: float = float(arr_f[i])
			if val_f > 0.05:
				parts_f.append("%s (+%.0f)" % [targets[i], val_f])
		if not parts_f.is_empty():
			return prefix + ", ".join(parts_f)
	return ""


func _find_unit_meta_by_key(ukey: String) -> Dictionary:
	for u in world.units_meta:
		if str(u.get("key", "")) == ukey:
			return u
	return {}


func _find_building_meta_by_key(bkey: String) -> Dictionary:
	for b in world.buildings_meta:
		var k: String = str(b.get("key", ""))
		if k == bkey:
			return b
		if bkey == "tc" and k == "town_center":
			return b
		if bkey == "tower" and k == "watch_tower":
			return b
	return {}


func _find_tech_meta_by_key(tkey: String) -> Dictionary:
	for t in world.techs_meta:
		if str(t.get("key", "")) == tkey:
			return t
	return {}


func _find_civ_meta_by_key(ckey: String) -> Dictionary:
	for c in world.civs_meta:
		if str(c.get("key", "")) == ckey:
			return c
	return {}


func _on_mode_changed(mname: String, detail: String) -> void:
	if mname != "build" and mname != "sandbox_build":
		_hide_build_cursor_pill()
	if mname != "normal":
		_hud_target_mode = ""
		_hud_target_bid = -1
	if mname == "normal":
		if _hud_target_mode.is_empty():
			_mode_banner.visible = false
	elif mname == "build":
		var bm := _find_building_meta_by_key(detail)
		var bname: String = str(bm.get("name", detail))
		_mode_banner.visible = true
		_mode_lbl.text = "Строительство: %s  ·  [Space] — поворот  ·  ПКМ / [Esc] — отмена" % bname
	elif mname == "sandbox_build":
		var bm := _find_building_meta_by_key(detail)
		var bname: String = str(bm.get("name", detail))
		var side_txt := "Союзник" if _sandbox_team == 0 else "Враг"
		_mode_banner.visible = true
		_mode_lbl.text = "Песочница (%s) · %s  ·  ЛКМ — поставить  ·  [Shift] — серия  ·  [Space] — поворот  ·  ПКМ / [Esc]" % [side_txt, bname]
	elif mname == "brush":
		var btitle: String = "Цветение"
		if detail == "thunder":
			btitle = "Гроза"
		elif detail == "gale":
			btitle = "Вихрь"
		elif detail == "sunrise":
			btitle = "Рассвет"
		_mode_banner.visible = true
		_mode_lbl.text = "Кисть Аматэрасу: %s  ·  ЛКМ — применить  ·  ПКМ / [Esc] — отмена" % btitle
	elif mname == "attack_move":
		_mode_banner.visible = true
		_mode_lbl.text = "Атака в движении  ·  ЛКМ по цели  ·  ПКМ / [Esc] — отмена"
	elif mname == "hero_skill":
		_mode_banner.visible = true
		_mode_lbl.text = "Способность героя (%s)  ·  ЛКМ — применить  ·  ПКМ / [Esc] — отмена" % detail
	else:
		_mode_banner.visible = true
		_mode_lbl.text = "Режим: %s %s  ·  ПКМ / [Esc] — отмена" % [mname.to_upper(), detail]


func _on_time_phase_changed(phase_name: String) -> void:
	_last_time_phase_raw = phase_name
	if _btn_time != null:
		var word: String = phase_name.split(" ")[0]
		_btn_time.text = Loc.translate_text(word)


func _toggle_sim_pause() -> void:
	if _is_net_client():
		return
	_user_paused = not _user_paused
	if world != null and world.sim_bridge != null:
		world.sim_bridge.SetPaused(_user_paused)
	if _btn_pause != null:
		_btn_pause.text = Loc.t("Пуск", "Resume") if _user_paused else Loc.t("Пауза", "Pause")
		_apply_button_styles(_btn_pause, COL_LACQUER_CARD, COL_GOLD_SOFT, 6, 1, 8, 4, _user_paused)
	_play_click()


func _cycle_speed() -> void:
	if _is_net_client():
		return
	_speed_idx = (_speed_idx + 1) % SPEEDS.size()
	var spd: float = SPEEDS[_speed_idx]
	_btn_speed.text = "%.1fx" % spd
	if world != null and world.sim_bridge != null:
		world.sim_bridge.SetGameSpeed(spd)
	_play_click()


func toggle_pause_modal() -> void:
	# Close [Enter] Chat, Clan Scroll Dossier, HUD sub-mode, or Karma scroll modal FIRST on [Esc] before Pause/Settings!
	if is_chat_focused():
		_close_chat_input()
		return
	if _clan_scroll_popup != null and _clan_scroll_popup.visible:
		_close_clan_scroll_popup()
		return
	if not _hud_target_mode.is_empty():
		_cancel_hud_target_mode()
		return
	if _karma_modal != null and _karma_modal.visible:
		close_karma_modal()
		return
	if _settings_modal.visible:
		_settings_modal.close_modal()
	else:
		if not _is_net_in_game():
			_paused_by_modal = true
			if world != null and world.sim_bridge != null:
				world.sim_bridge.SetPaused(true)
		_settings_modal.open_pause_menu()


func _on_settings_closed() -> void:
	if _paused_by_modal:
		_paused_by_modal = false
		if world != null and world.sim_bridge != null and not _is_net_in_game():
			world.sim_bridge.SetPaused(_user_paused)


func _on_reveal_toggled(revealed: bool) -> void:
	if _is_net_client():
		return
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.reveal_map = revealed
	if world != null and world.sim_bridge != null:
		world.sim_bridge.CmdSetRevealMap(revealed)


func _on_restart_match() -> void:
	get_tree().paused = false
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		# ALWAYS generate a guaranteed brand-new map seed on Rematch (Реванш) so every match has fresh terrain/rivers/forests!
		var old_seed := int(gs.seed)
		gs.seed_explicit = false
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var new_seed := (int(Time.get_ticks_usec()) ^ rng.randi()) & 0x007FFFFF
		if new_seed < 1000 or new_seed == old_seed:
			new_seed = rng.randi_range(1000, 9999999)
			if new_seed == old_seed:
				new_seed += 137
		gs.seed = new_seed
	if world != null and world.sim_bridge != null:
		world.sim_bridge.StopMatch()
	get_tree().reload_current_scene()


func _on_return_to_menu() -> void:
	get_tree().paused = false
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		nm.leave_room()
	if world != null and world.sim_bridge != null:
		world.sim_bridge.StopMatch()
	get_tree().call_deferred("change_scene_to_file", "res://scenes/main_menu.tscn")


func _toggle_hud_visibility() -> void:
	_hud_visible = not _hud_visible
	_root.visible = _hud_visible
	if not _hud_visible:
		_hide_smart_tooltip()
		_close_clan_scroll_popup()
		_hide_build_cursor_pill()


func _on_gs_perf_overlay_changed(on: bool) -> void:
	_perf_visible = on
	if _perf_panel != null:
		_perf_panel.visible = _perf_visible
	if _settings_modal != null and _settings_modal.has_method("set_perf_overlay_external"):
		_settings_modal.set_perf_overlay_external(_perf_visible)


func _on_toast_notice(msg: String, accent: Color = COL_GOLD_BRIGHT) -> void:
	if _calligraphy_banner != null and not msg.strip_edges().is_empty():
		_calligraphy_banner.show_callout("報", msg.strip_edges(), "", accent, 1.5, false)


func _toggle_perf_visibility() -> void:
	_set_perf_visibility(not _perf_visible)


func _set_perf_visibility(on: bool) -> void:
	_perf_visible = on
	if _perf_panel != null:
		_perf_panel.visible = _perf_visible
	Engine.set_meta("knk_show_perf", _perf_visible)
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		var cur_gs: Variant = gs.get("show_perf_overlay")
		if cur_gs == null or bool(cur_gs) != _perf_visible:
			if gs.has_method("set_show_perf_overlay"):
				gs.call("set_show_perf_overlay", _perf_visible)
			elif cur_gs != null:
				gs.set("show_perf_overlay", _perf_visible)
	if _settings_modal != null and _settings_modal.has_method("set_perf_overlay_external"):
		_settings_modal.set_perf_overlay_external(_perf_visible)


func _play_click() -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("ui_click", -5.0, 0.04, 50)


# =============================================================================
# 13. Multiplayer Live Ping Pill, [Enter] Chat & Authoritative Command Routing
# =============================================================================

func is_chat_focused() -> bool:
	return _chat_input != null and _chat_input_panel != null and _chat_input_panel.visible and _chat_input.has_focus()


func _is_net_in_game() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_in_game") and nm.is_in_game()


func _is_net_client() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_net_client") and nm.is_net_client()


func _send_net_cmd(cmd_name: String, args: Array) -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("send_cmd"):
		nm.send_cmd(cmd_name, args)


func _bind_network_manager() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	_nm_bound = nm
	if nm.has_signal("chat_message_received") and not nm.chat_message_received.is_connected(_on_net_chat_received):
		nm.chat_message_received.connect(_on_net_chat_received)
	if nm.has_signal("telemetry_updated") and not nm.telemetry_updated.is_connected(_on_net_telemetry_updated):
		nm.telemetry_updated.connect(_on_net_telemetry_updated)

	var in_mp := _is_net_in_game()
	if _net_ping_pill != null:
		_net_ping_pill.visible = in_mp
	if _chat_root != null:
		_chat_root.visible = in_mp
	if _btn_time != null and world != null:
		_btn_time.visible = world.can_manual_cycle_time_of_day()
	if _is_net_client():
		if _btn_pause != null:
			_btn_pause.visible = false
			_btn_pause.disabled = true
			_btn_pause.tooltip_text = Loc.t("Паузой управляет Хост комнаты", "Only the room Host controls Pause")
		if _btn_speed != null:
			_btn_speed.visible = false
			_btn_speed.disabled = true
			_btn_speed.tooltip_text = Loc.t("Скоростью управляет Хост комнаты", "Only the room Host controls Speed")
	else:
		if _btn_pause != null:
			_btn_pause.visible = true
			_btn_pause.disabled = false
		if _btn_speed != null:
			_btn_speed.visible = true
			_btn_speed.disabled = false

	if in_mp:
		_refresh_network_ping_pill()
		# Replay last few lobby chat entries cleanly into the match chat panel
		var hist: Variant = nm.get("chat_history")
		if hist is Array:
			var arr: Array = hist
			var start_i: int = maxi(0, arr.size() - 4)
			for i in range(start_i, arr.size()):
				var entry: Dictionary = arr[i]
				_append_chat_line(
					str(entry.get("sender", "Система")),
					int(entry.get("team", -1)),
					str(entry.get("text", "")),
					str(entry.get("time", ""))
				)


func _unbind_network_manager() -> void:
	if _nm_bound == null or not is_instance_valid(_nm_bound):
		_nm_bound = null
		return
	if _nm_bound.has_signal("chat_message_received") and _nm_bound.chat_message_received.is_connected(_on_net_chat_received):
		_nm_bound.chat_message_received.disconnect(_on_net_chat_received)
	if _nm_bound.has_signal("telemetry_updated") and _nm_bound.telemetry_updated.is_connected(_on_net_telemetry_updated):
		_nm_bound.telemetry_updated.disconnect(_on_net_telemetry_updated)
	_nm_bound = null


func _on_net_telemetry_updated(_stats: Dictionary) -> void:
	_refresh_network_ping_pill()


func _refresh_network_ping_pill() -> void:
	if _net_ping_pill == null or _net_ping_lbl == null:
		return
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null or not nm.has_method("is_in_game") or not nm.is_in_game():
		_net_ping_pill.visible = false
		return
	_net_ping_pill.visible = true

	var stats: Dictionary = nm.get_network_telemetry() if nm.has_method("get_network_telemetry") else {}
	var rtt: float = float(stats.get("rtt_ms", 0.0))
	var jitter: float = float(stats.get("jitter_ms", 0.0))
	var rx_k: float = float(stats.get("rx_kbps", 0.0))
	var tx_k: float = float(stats.get("tx_kbps", 0.0))
	var qual: String = str(stats.get("quality_label", "Отлично"))

	var net_label: String = str(stats.get("primary_label", ""))
	if net_label.is_empty() and nm.has_method("get_primary_address_info"):
		var ainfo: Dictionary = nm.get_primary_address_info()
		net_label = str(ainfo.get("badge", "LAN"))
	if net_label.is_empty():
		net_label = "LAN"

	var col: Color
	if rtt < 45.0:
		col = Color(0.30, 0.90, 0.56) # Emerald
	elif rtt < 100.0:
		col = Color(0.98, 0.84, 0.36) # Burnished Gold
	else:
		col = Color(0.94, 0.32, 0.28) # Imperial Vermilion

	var is_host: bool = nm.has_method("is_net_host") and nm.is_net_host()
	var qual_loc: String = Loc.translate_text(qual)
	if is_host and rtt <= 0.1:
		_net_ping_lbl.text = Loc.t("● %s · ХОСТ · Отлично", "● %s · HOST · Great") % net_label
	else:
		_net_ping_lbl.text = "● %s · %d ms · %s" % [net_label, int(round(rtt)), qual_loc]
	_net_ping_lbl.add_theme_color_override("font_color", col)
	_net_ping_pill.tooltip_text = Loc.t(
		"Сетевой бой (%s)\nПинг: %.1f ms | Джиттер: %.1f ms\nRX: %.1f KB/s | TX: %.1f KB/s\n[Enter] — открыть чат",
		"Multiplayer Battle (%s)\nPing: %.1f ms | Jitter: %.1f ms\nRX: %.1f KB/s | TX: %.1f KB/s\n[Enter] — open chat"
	) % [
		Loc.t("Хост", "Host") if is_host else Loc.t("Клиент", "Client"), rtt, jitter, rx_k, tx_k
	]


func _open_chat_input() -> void:
	if _chat_root == null or _chat_input_panel == null or _chat_input == null:
		return
	_chat_root.visible = true
	_chat_input_panel.visible = true
	if _chat_log_panel != null:
		_chat_log_panel.modulate.a = 1.0
	_chat_input.clear()
	_chat_input.grab_focus()


func _close_chat_input() -> void:
	if _chat_input != null:
		_chat_input.clear()
		_chat_input.release_focus()
	if _chat_input_panel != null:
		_chat_input_panel.visible = false
	_chat_fade_timer = 5.0 if _chat_msg_count > 0 else 0.0


func _on_chat_text_submitted(raw_text: String) -> void:
	var msg := raw_text.strip_edges()
	if not msg.is_empty():
		var nm := get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("send_chat"):
			nm.send_chat(msg)
	_close_chat_input()


func _on_net_chat_received(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	_append_chat_line(sender_name, sender_team, text, ts)


func _append_chat_line(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	if _chat_log == null or _chat_log_panel == null:
		return
	var team_cols := [
		Color(0.35, 0.68, 1.0),
		Color(0.96, 0.36, 0.32),
		Color(0.32, 0.88, 0.56),
		Color(0.98, 0.78, 0.28),
		Color(0.76, 0.50, 0.98),
	]
	var hex := "#9eb8d8"
	if sender_team >= 0 and sender_team < team_cols.size():
		hex = "#" + (team_cols[sender_team] as Color).to_html(false)
	var safe_s := sender_name.replace("[", "(").replace("]", ")")
	var safe_t := text.replace("[", "(").replace("]", ")")
	var time_prefix := ("[color=#8c8678][%s][/color] " % ts.substr(0, 5)) if ts.length() >= 5 else ""
	_chat_log.append_text("%s[color=%s][b]%s:[/b][/color] [color=#f2ead9]%s[/color]\n" % [time_prefix, hex, safe_s, safe_t])
	_chat_msg_count += 1
	_chat_fade_timer = 9.0
	_chat_log_panel.modulate.a = 1.0


func _cmd_patrol(unit_ids: PackedInt32Array, x: float, z: float) -> void:
	if _is_net_client():
		_send_net_cmd("patrol", [unit_ids, x, z])
	elif world != null and world.sim_bridge != null:
		if world.sim_bridge.has_method("CmdPatrol"):
			world.sim_bridge.CmdPatrol(unit_ids, x, z)
		else:
			world.sim_bridge.CmdMove(unit_ids, x, z, true, false)


func _cmd_set_rally_point(bid: int, x: float, z: float) -> void:
	if _is_net_client():
		_send_net_cmd("set_rally_point", [bid, x, z])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdSetRallyPoint"):
		world.sim_bridge.CmdSetRallyPoint(bid, x, z)


func _cmd_train(bid: int, ukey: String) -> void:
	if world != null:
		var lp := world.get_local_player_dict()
		var cur_pop := int(lp.get("pop", 0))
		var max_pop := int(lp.get("pop_cap", 0))
		if max_pop > 0 and cur_pop >= max_pop:
			_pop_warn_flash_timer = 2.8
			push_toast("Нет места для населения (%d/%d)! Постройте Дом (Минка)." % [cur_pop, max_pop], Color(1.0, 0.34, 0.28), 4.5)
	if _is_net_client():
		_send_net_cmd("train", [bid, ukey])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdTrain(bid, ukey)


func _cmd_research(bid: int, tkey: String) -> void:
	if _is_net_client():
		_send_net_cmd("research", [bid, tkey])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdResearch(bid, tkey)


func _cmd_age_up(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("age_up", [bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdAgeUp(bid)


func _cmd_trade(res_key: String, is_buy: bool) -> void:
	if _is_net_client():
		_send_net_cmd("trade", [res_key, is_buy])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdTrade(res_key, is_buy)


func _cmd_send_tribute(to_team: int, res_key: String, amount: int) -> void:
	if _is_net_client():
		_send_net_cmd("send_tribute", [to_team, res_key, amount])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdSendTribute"):
		world.sim_bridge.call("CmdSendTribute", to_team, res_key, amount)


func _cmd_dip_propose(target_team: int) -> void:
	if _is_net_client():
		_send_net_cmd("dip_propose", [target_team])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdProposeDiplomacy"):
		world.sim_bridge.call("CmdProposeDiplomacy", target_team)


func _cmd_dip_respond(proposer_team: int, accept: bool) -> void:
	if _is_net_client():
		_send_net_cmd("dip_respond", [proposer_team, accept])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdRespondDiplomacy"):
		world.sim_bridge.call("CmdRespondDiplomacy", proposer_team, accept)


func _cmd_dip_break(partner_team: int) -> void:
	if _is_net_client():
		_send_net_cmd("dip_break", [partner_team])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdBreakDiplomacy"):
		world.sim_bridge.call("CmdBreakDiplomacy", partner_team)


func _cmd_dip_cancel_attack(partner_team: int) -> void:
	if _is_net_client():
		_send_net_cmd("dip_cancel_attack", [partner_team])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdCancelPartnerAttack"):
		world.sim_bridge.call("CmdCancelPartnerAttack", partner_team)


func _cmd_set_stance(unit_ids: PackedInt32Array, stance_key: String) -> void:
	if _is_net_client():
		_send_net_cmd("set_stance", [unit_ids, stance_key])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdSetStance(unit_ids, stance_key)


func _cmd_set_formation(unit_ids: PackedInt32Array, form_key: String) -> void:
	if _is_net_client():
		_send_net_cmd("set_formation", [unit_ids, form_key])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdSetFormation(unit_ids, form_key)


func _cmd_activate_stealth(unit_ids: PackedInt32Array) -> void:
	if _is_net_client():
		_send_net_cmd("activate_stealth", [unit_ids])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdActivateStealth(unit_ids)


func _cmd_detonate_cart(unit_ids: PackedInt32Array) -> void:
	if _is_net_client():
		_send_net_cmd("detonate_cart", [unit_ids])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdDetonateCart"):
		world.sim_bridge.call("CmdDetonateCart", unit_ids)


func _cmd_cast_sunmo_gift() -> void:
	if _is_net_client():
		_send_net_cmd("cast_sunmo_gift", [])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdCastSunmoGift"):
		world.sim_bridge.call("CmdCastSunmoGift")


func _cmd_dismiss_dialog(dialog_id: int = -1) -> void:
	if _is_net_client():
		_send_net_cmd("dismiss_dialog", [dialog_id])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdDismissDialog"):
		world.sim_bridge.call("CmdDismissDialog", dialog_id)


func _cmd_accept_quest(quest_id: int) -> void:
	if _is_net_client():
		_send_net_cmd("accept_quest", [quest_id])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdAcceptQuest"):
		world.sim_bridge.call("CmdAcceptQuest", quest_id)


func _cmd_gather_enterprise(unit_ids: PackedInt32Array, enterprise_id: int, queued: bool = false) -> void:
	if _is_net_client():
		_send_net_cmd("gather_enterprise", [unit_ids, enterprise_id, queued])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdGatherEnterprise"):
		world.sim_bridge.call("CmdGatherEnterprise", unit_ids, enterprise_id, queued)


func _cmd_ungarrison(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("ungarrison", [bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdUngarrison(bid)


func _cmd_town_bell(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("town_bell", [bid])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdTownBell"):
		world.sim_bridge.CmdTownBell(bid)


func _cmd_ungarrison_unit(bid: int, uid: int) -> void:
	if _is_net_client():
		_send_net_cmd("ungarrison_unit", [bid, uid])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdUngarrisonUnit"):
		world.sim_bridge.CmdUngarrisonUnit(bid, uid)


func _cmd_call_town_guards(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("summon_town_guard", [bid])
	elif world != null and world.sim_bridge != null:
		if world.sim_bridge.has_method("CmdSummonTownGuard"):
			world.sim_bridge.call("CmdSummonTownGuard", bid)
		elif world.sim_bridge.has_method("CmdCallTownGuards"):
			world.sim_bridge.CmdCallTownGuards(bid)


func _cmd_demolish_building(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("demolish_building", [bid])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdDemolishBuilding"):
		world.sim_bridge.call("CmdDemolishBuilding", bid)
		if world.selected_building_id == bid:
			world.set_selection(PackedInt32Array(), -1)


func _cmd_toggle_gate_lock(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("toggle_gate_lock", [bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdToggleGateLock(bid)


func _cmd_pray_altar(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("pray_altar", [bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdPrayAltar(bid)


func _cmd_stop(unit_ids: PackedInt32Array) -> void:
	if _is_net_client():
		_send_net_cmd("stop", [unit_ids])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdStop"):
		world.sim_bridge.CmdStop(unit_ids)


func _cmd_repair(builders: PackedInt32Array, bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("repair", [builders, bid, false])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdRepair(builders, bid, false)


# =============================================================================
# 14. Sacred Torii Ascension Pill, 4th Brush Nichirin Icon & Radial Cooldown Sweep
# =============================================================================

func _fetch_hud_state() -> Dictionary:
	# On MP Clients, prefer authoritative Host-replicated NetworkManager.get_hud_state() over local map-only SimBridge!
	if _is_net_client():
		var nm := get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("get_hud_state"):
			var raw_net: Variant = nm.call("get_hud_state")
			if raw_net is Dictionary:
				var out_net := (raw_net as Dictionary).duplicate(false)
				out_net["_from_net"] = true
				return out_net
		return {}
	if world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetHudState"):
		var raw: Variant = world.sim_bridge.call("GetHudState")
		if raw is Dictionary:
			return raw as Dictionary
	return {}


func set_qa_sacred_ascension_preview(team: int, timer: float = 179.0) -> void:
	# QA helper for --qa-sacred-ascension visual verification screenshots!
	_qa_sacred_preview_team = team
	_qa_sacred_preview_timer = maxf(0.0, timer)
	if world != null:
		_refresh_sacred_torii_pill(_fetch_hud_state(), world.latest_snapshot)


func push_toast(msg: String, accent: Color = COL_GOLD_BRIGHT, duration: float = 4.5) -> void:
	if _sacred_toast_panel == null or _sacred_toast_lbl == null or msg.strip_edges().is_empty():
		return
	_sacred_toast_lbl.text = msg.strip_edges()
	_sacred_toast_lbl.add_theme_color_override("font_color", accent)
	var bg_col := Color(0.18, 0.055, 0.055, 0.95) if (accent.r > 0.85 and accent.g < 0.45) else Color(0.095, 0.072, 0.098, 0.95)
	_sacred_toast_panel.add_theme_stylebox_override("panel", _make_lacquer_style(bg_col, accent, 8, 2, 16, 6))
	_sacred_toast_duration = maxf(1.5, duration)
	_sacred_toast_timer = _sacred_toast_duration
	_sacred_toast_panel.modulate.a = 1.0
	_sacred_toast_panel.visible = true


func _collect_sacred_sites_list(snap: Dictionary) -> Array:
	if world != null and world.has_method("get_sacred_sites"):
		var w_sites: Variant = world.call("get_sacred_sites")
		if w_sites is Array and not (w_sites as Array).is_empty():
			return w_sites as Array
	if _is_net_client():
		var snap_s: Variant = snap.get("sacred_sites", [])
		if snap_s is Array:
			return snap_s as Array
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("GetSacredSites"):
		var raw_sites: Variant = world.sim_bridge.call("GetSacredSites")
		if raw_sites is Array and not (raw_sites as Array).is_empty():
			return raw_sites as Array
	var fallback_s: Variant = snap.get("sacred_sites", [])
	return (fallback_s as Array) if (fallback_s is Array) else []


func _refresh_sacred_torii_pill(hud_st: Dictionary, snap: Dictionary) -> void:
	if _torii_pill_btn == null or _torii_lbl == null:
		return

	var sites_list: Array = _collect_sacred_sites_list(snap)
	var owned: int = int(hud_st.get("sacred_sites_owned", snap.get("sacred_sites_owned", 0)))
	var total: int = int(hud_st.get("sacred_sites_total", snap.get("sacred_sites_total", 3)))
	var sv_team: int = int(hud_st.get("sacred_victory_team", snap.get("sacred_victory_team", -1)))
	var sv_timer: float = float(hud_st.get("sacred_victory_timer", snap.get("sacred_victory_timer", 0.0)))

	# Fallback calculation from live sites array if GetHudState doesn't supply counts
	if not hud_st.has("sacred_sites_total") and not sites_list.is_empty():
		total = sites_list.size()
		owned = 0
		for s_var in sites_list:
			if s_var is Dictionary and int((s_var as Dictionary).get("owner_team", -1)) == world.local_team:
				owned += 1

	# Deterministic QA override (--qa-sacred-ascension)
	if _qa_sacred_preview_team >= 0:
		total = maxi(3, total)
		owned = total if _qa_sacred_preview_team == world.local_team else owned
		sv_team = _qa_sacred_preview_team
		sv_timer = _qa_sacred_preview_timer

	var show_pill: bool = total > 0
	_torii_pill_btn.visible = show_pill
	if not show_pill:
		_torii_active_victory_team = -1
		return

	var prev_sv: int = _prev_sacred_victory_team
	_torii_active_victory_team = sv_team

	if sv_team >= 0:
		var is_local: bool = (sv_team == world.local_team)
		var sec_left: int = maxi(0, int(ceil(sv_timer)))
		var mm: int = sec_left / 60
		var ss: int = sec_left % 60
		_torii_lbl.text = Loc.t("Тории %d/%d · %d:%02d", "Torii %d/%d · %d:%02d") % [total, total, mm, ss]
		_torii_pill_btn.custom_minimum_size = Vector2(164.0, 38.0)
		if is_local:
			_torii_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
			if prev_sv != sv_team:
				_apply_button_styles(_torii_pill_btn, Color(0.32, 0.16, 0.06, 0.97), COL_GOLD_BRIGHT, 8, 2, 10, 4, true)
				if _torii_icon_ctrl != null and _torii_icon_ctrl.has_method("set_accent"):
					_torii_icon_ctrl.call("set_accent", Color(1.0, 0.84, 0.28, 1.0))
		else:
			_torii_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.68, 1.0))
			if prev_sv != sv_team:
				_apply_button_styles(_torii_pill_btn, Color(0.38, 0.08, 0.08, 0.97), Color(1.0, 0.30, 0.24, 1.0), 8, 2, 10, 4, false)
				if _torii_icon_ctrl != null and _torii_icon_ctrl.has_method("set_accent"):
					_torii_icon_ctrl.call("set_accent", Color(1.0, 0.34, 0.26, 1.0))
	else:
		_torii_lbl.text = Loc.t("Тории %d/%d", "Torii %d/%d") % [owned, total]
		_torii_pill_btn.custom_minimum_size = Vector2(118.0, 38.0)
		_torii_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT if owned > 0 else COL_HEADING)
		if prev_sv >= 0:
			_apply_button_styles(_torii_pill_btn, Color(0.11, 0.082, 0.11, 0.94), COL_GOLD_LINE, 8, 1, 10, 4, false)
			if _torii_icon_ctrl != null and _torii_icon_ctrl.has_method("set_accent"):
				_torii_icon_ctrl.call("set_accent", Color(0.92, 0.26, 0.18, 1.0))

	# Track Ascension transition first so 3/3 victory banner takes priority over 1/3..2/3 site banner on the same frame
	var ascension_started_now: bool = (sv_team >= 0 and prev_sv < 0)
	if ascension_started_now:
		on_sacred_event("sacred_victory_started", sv_team)
	elif sv_team < 0 and prev_sv >= 0 and int(snap.get("winner", -1)) < 0:
		on_sacred_event("sacred_victory_broken", prev_sv)

	# Track per-site Sacred Torii ownership transitions (works identically in SP, Training, AND Render Cloud MP!)
	if not sites_list.is_empty():
		if not _sacred_owners_initialized:
			_sacred_owners_initialized = true
			for s_var in sites_list:
				if s_var is Dictionary:
					var sd: Dictionary = s_var as Dictionary
					var sid: int = int(sd.get("id", -1))
					if sid >= 0:
						_prev_sacred_owners[sid] = int(sd.get("owner_team", -1))
		else:
			for s_var in sites_list:
				if not (s_var is Dictionary):
					continue
				var sd: Dictionary = s_var as Dictionary
				var sid: int = int(sd.get("id", -1))
				if sid < 0:
					continue
				var new_owner: int = int(sd.get("owner_team", -1))
				var prev_owner: int = int(_prev_sacred_owners.get(sid, -1))
				if new_owner != prev_owner:
					_prev_sacred_owners[sid] = new_owner
					var sname: String = str(sd.get("name", "Священные Тории")).strip_edges()
					if sname.is_empty():
						sname = "Священные Тории"
					if new_owner == world.local_team:
						if not ascension_started_now:
							on_sacred_event("sacred_site_captured", new_owner, sname, owned, total)
						else:
							push_toast("%s (%d/%d) — +1.5 Золота/с и +1.15 Духа/с · Удержите 3:00!" % [sname, owned, total], COL_GOLD_BRIGHT, 5.0)
					elif new_owner >= 0:
						if not ascension_started_now:
							on_sacred_event("sacred_site_captured", new_owner, sname, owned, total)
					elif prev_owner == world.local_team:
						on_sacred_event("sacred_site_lost", prev_owner, sname, owned, total)

	_prev_sacred_victory_team = sv_team


func on_sacred_event(ev_type: String, team: int = -1, site_name: String = "Священные Тории", owned: int = 1, total: int = 3) -> void:
	var is_local: bool = (world != null and team == world.local_team)
	var clean_name: String = site_name.strip_edges() if not site_name.strip_edges().is_empty() else "Священные Тории"
	if ev_type == "sacred_site_captured":
		if is_local:
			if _calligraphy_banner != null:
				_calligraphy_banner.show_callout(
					"神域",
					"ТОРИИ ЗАХВАЧЕНЫ (%d/%d)" % [owned, total],
					"%s · +1.5 Золота/с · +1.15 Духа/с · Удержите все %d для победы!" % [clean_name, total],
					COL_GOLD_BRIGHT,
					3.0,
					true
				)
			push_toast("%s (%d/%d) захвачены · +1.5 Золота/с и +1.15 Духа/с!" % [clean_name, owned, total], COL_GOLD_BRIGHT, 4.8)
		else:
			if _calligraphy_banner != null:
				_calligraphy_banner.show_callout(
					"警鐘",
					"ВРАГ ЗАХВАТИЛ ТОРИИ",
					"%s под контролем врага — отбейте святилище!" % clean_name,
					Color(0.98, 0.30, 0.24, 1.0),
					2.6,
					true
				)
			push_toast("Враг захватил %s — отбейте святилище!" % clean_name, Color(0.98, 0.34, 0.28, 1.0), 4.5)
	elif ev_type == "sacred_site_lost":
		if _calligraphy_banner != null:
			_calligraphy_banner.show_callout(
				"破陣",
				"ТОРИИ ПОТЕРЯНЫ",
				"%s нейтрализованы — приток золота и духа остановлен" % clean_name,
				Color(0.96, 0.64, 0.26, 1.0),
				2.4,
				false
			)
		push_toast("%s нейтрализованы — приток золота и духа остановлен" % clean_name, Color(0.96, 0.64, 0.26, 1.0), 4.2)
	elif ev_type == "sacred_victory_started":
		if is_local:
			if _calligraphy_banner != null:
				_calligraphy_banner.show_callout(
					"昇天",
					"БОЖЕСТВЕННОЕ ВОЗНЕСЕНИЕ",
					"Божественное Вознесение началось — удержите все 5 Тории 3:00!",
					Color(1.0, 0.78, 0.24, 1.0),
					2.6,
					true
				)
			push_toast("Все 5 Тории под контролем! +7.5 Золота/с · +1.75 Духа/с · Удержите 3:00!", COL_GOLD_BRIGHT, 5.2)
		else:
			if _calligraphy_banner != null:
				_calligraphy_banner.show_callout(
					"警鐘",
					"ВРАЖЕСКОЕ ВОЗНЕСЕНИЕ!",
					"Враг удерживает все 5 Тории — оспорьте святилище за 3:00!",
					Color(0.98, 0.30, 0.24, 1.0),
					2.6,
					true
				)
			push_toast("ВРАЖЕСКОЕ ВОЗНЕСЕНИЕ! Оспорьте хотя бы 1 Тории за 3:00!", Color(0.98, 0.30, 0.24, 1.0), 5.2)
	elif ev_type == "sacred_victory_broken":
		if _calligraphy_banner != null:
			_calligraphy_banner.show_callout(
				"破陣",
				"ВОЗНЕСЕНИЕ ПРЕРВАНО",
				"Вознесение прервано — Тории оспорены!",
				COL_GOLD_BRIGHT,
				2.1,
				false
			)
		push_toast("Вознесение прервано — Тории оспорены!", COL_GOLD_BRIGHT, 4.0)


func _find_snapshot_treasure_by_id(tid: int) -> Dictionary:
	if world == null or tid < 0:
		return {}
	var trs: Variant = world.latest_snapshot.get("treasures", [])
	if trs is Array:
		for tv in (trs as Array):
			if tv is Dictionary and int((tv as Dictionary).get("id", -1)) == tid:
				return tv as Dictionary
	return {}


func _poll_treasure_claimed_transitions(snap: Dictionary) -> void:
	if world == null or snap.is_empty():
		return
	var trs: Variant = snap.get("treasures", [])
	if not (trs is Array):
		return
	var arr: Array = trs as Array
	if arr.is_empty():
		return
	if not _treasures_claim_initialized:
		_treasures_claim_initialized = true
		for tv in arr:
			if tv is Dictionary:
				var td: Dictionary = tv as Dictionary
				var tid: int = int(td.get("id", -1))
				if tid >= 0:
					_prev_treasures_claimed[tid] = bool(td.get("claimed", false))
		return

	for tv in arr:
		if not (tv is Dictionary):
			continue
		var td: Dictionary = tv as Dictionary
		var tid: int = int(td.get("id", -1))
		if tid < 0:
			continue
		var now_claimed: bool = bool(td.get("claimed", false))
		var was_claimed: bool = bool(_prev_treasures_claimed.get(tid, false))
		_prev_treasures_claimed[tid] = now_claimed
		if now_claimed and not was_claimed:
			var claimed_by: int = int(td.get("claimed_by", -1))
			if claimed_by == world.local_team:
				var tkind: int = int(td.get("kind", 0))
				var tname: String = str(td.get("name", "")).strip_edges()
				if tname.is_empty():
					tname = "Реликварий Сакуры" if tkind == 1 else "Сундук Кобан"
				var reward_txt: String = str(td.get("reward_text", "")).strip_edges()
				_announce_treasure_claimed(tid, tname, reward_txt)


func _announce_treasure_claimed(tid: int, shrine_name: String, reward_text: String) -> void:
	if tid >= 0 and _announced_claimed_treasures.has(tid):
		return
	if tid >= 0:
		_announced_claimed_treasures[tid] = true
	var clean_name: String = shrine_name.strip_edges() if not shrine_name.strip_edges().is_empty() else "Древний клад"
	var clean_reward: String = reward_text.strip_edges() if not reward_text.strip_edges().is_empty() else "Дары Ками и золото в казну"
	if _calligraphy_banner != null:
		_calligraphy_banner.show_callout(
			"秘宝",
			"Клад «%s» получен!" % clean_name,
			"Получено: %s" % clean_reward,
			COL_GOLD_BRIGHT,
			3.2,
			true
		)
	push_toast("Клад «%s» получен! Получено: %s" % [clean_name, clean_reward], COL_GOLD_BRIGHT, 5.5)


func on_treasure_claimed_event(detail: String, team: int = -1, tid: int = -1) -> void:
	if world != null and team >= 0 and team != world.local_team:
		return
	var s_name: String = "Древний клад"
	var s_reward: String = detail.strip_edges()
	if detail.contains("|"):
		var parts := detail.split("|", false, 1)
		if parts.size() >= 1 and not parts[0].strip_edges().is_empty():
			s_name = parts[0].strip_edges()
		if parts.size() >= 2:
			s_reward = parts[1].strip_edges()
	elif tid >= 0:
		var td := _find_snapshot_treasure_by_id(tid)
		if not td.is_empty():
			var fn: String = str(td.get("name", "")).strip_edges()
			var fr: String = str(td.get("reward_text", "")).strip_edges()
			if not fn.is_empty():
				s_name = fn
			if not fr.is_empty():
				s_reward = fr
	_announce_treasure_claimed(tid, s_name, s_reward)


func _on_torii_pill_pressed() -> void:
	_play_click()
	if world == null or cam_input == null:
		return
	var sites: Array = []
	if world.sim_bridge != null and world.sim_bridge.has_method("GetSacredSites"):
		var raw: Variant = world.sim_bridge.call("GetSacredSites")
		if raw is Array:
			sites = raw as Array
	if sites.is_empty():
		var snap_sites: Variant = world.latest_snapshot.get("sacred_sites", [])
		if snap_sites is Array:
			sites = snap_sites as Array
	if sites.is_empty():
		return
	var idx: int = _torii_cycle_cursor % sites.size()
	_torii_cycle_cursor = (idx + 1) % sites.size()
	var s_var: Variant = sites[idx]
	if s_var is Dictionary:
		var s: Dictionary = s_var as Dictionary
		var sx: float = float(s.get("x", 0.0))
		var sz: float = float(s.get("z", 0.0))
		var sy: float = float(s.get("y", world.sample_terrain_height(sx, sz)))
		cam_input.jump_to_world(Vector3(sx, sy, sz))


func _make_sunrise_sun_disc_texture() -> ImageTexture:
	if _sunrise_tex_cache != null:
		return _sunrise_tex_cache

	# Crisp 128x128 painted Edo inkwell Nichirin Sun-Disc in #ffb838 matching the other 3 brush seals (ZERO emojis!)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5, sz * 0.5)
	var bg_lacquer := Color(0.085, 0.062, 0.095, 1.0)
	var gold_outer := Color(1.0, 0.722, 0.220, 1.0) # #ffb838
	var gold_bright := Color(1.0, 0.910, 0.540, 1.0)
	var vermilion := Color(0.920, 0.295, 0.140, 1.0)

	for y in range(sz):
		for x in range(sz):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - c
			var r := p.length()
			var ang := atan2(p.y, p.x)
			var col := bg_lacquer

			# Warm amber-gold dawn aura glowing from center
			var halo_t := clampf(1.0 - r / 60.0, 0.0, 1.0)
			col = col.lerp(Color(0.55, 0.28, 0.08, 1.0), halo_t * halo_t * 0.85)

			# 12 crisp alternating Japanese Nichirin golden sunbeams
			var ray_phase := fposmod(ang + PI, TAU / 12.0) / (TAU / 12.0)
			var ray_dist := absf(ray_phase - 0.5) * 2.0
			var ray_idx := int(floor(fposmod(ang + PI, TAU) / (TAU / 12.0)))
			var ray_max_r := 56.0 if (ray_idx % 2 == 0) else 46.0
			var ray_w := lerpf(0.46, 0.05, clampf((r - 22.0) / maxf(1.0, ray_max_r - 22.0), 0.0, 1.0))
			if r >= 20.0 and r <= ray_max_r and ray_dist < ray_w:
				var edge_aa := clampf((ray_w - ray_dist) * 8.0, 0.0, 1.0) * clampf((ray_max_r - r) * 0.65, 0.0, 1.0)
				var ray_col := gold_bright.lerp(gold_outer, clampf((r - 22.0) / 30.0, 0.0, 1.0))
				col = col.lerp(ray_col, edge_aa)

			# Glowing crimson-gold solar halo ring
			var ring_d := absf(r - 25.5)
			if ring_d < 3.0:
				var ring_aa := clampf((3.0 - ring_d) / 3.0, 0.0, 1.0)
				col = col.lerp(vermilion, ring_aa * 0.92)

			# Blazing golden solar core orb
			if r < 23.5:
				var disc_aa := clampf((23.5 - r) * 0.95, 0.0, 1.0)
				var inner_t := clampf(r / 23.0, 0.0, 1.0)
				var disc_col := Color(1.0, 0.985, 0.86, 1.0).lerp(gold_bright, inner_t * 0.65).lerp(gold_outer, pow(inner_t, 1.8) * 0.85)
				col = col.lerp(disc_col, disc_aa)

			img.set_pixel(x, y, col)

	_sunrise_tex_cache = ImageTexture.create_from_image(img)
	return _sunrise_tex_cache


# =============================================================================
# 15. Private Per-Team Quest Scroll, Goddess Sunmo UI, Universal Object Inspector
#     & Sleek Contextual Hover Tooltip (Wave 2B)
# =============================================================================

func _extract_local_team_dialog(snap: Dictionary) -> Dictionary:
	if world == null or snap.is_empty():
		return {}
	var lt: int = world.local_team
	var td_raw: Variant = snap.get("team_dialogs", null)
	if td_raw is Dictionary:
		var td_map: Dictionary = td_raw as Dictionary
		var key: String = str(lt)
		if td_map.has(key) and td_map[key] is Dictionary:
			var entry: Dictionary = td_map[key] as Dictionary
			if int(entry.get("team", lt)) == lt and not str(entry.get("title", "")).strip_edges().is_empty():
				return entry
		# Strict isolation: when team_dialogs is present, only accept flat dialog_* if explicitly owned by local_team!
	var owner_team: int = int(snap.get("dialog_owner_team", -1))
	var dtitle: String = str(snap.get("dialog_title", "")).strip_edges()
	if owner_team == lt and not dtitle.is_empty():
		return {
			"id": int(snap.get("dialog_id", 0)),
			"team": owner_team,
			"speaker": str(snap.get("dialog_speaker", "")),
			"title": dtitle,
			"text": str(snap.get("dialog_text", "")),
			"quest_kind": str(snap.get("dialog_quest_kind", "")),
			"target_x": float(snap.get("dialog_target_x", 0.0)),
			"target_z": float(snap.get("dialog_target_z", 0.0)),
			"has_target": bool(snap.get("dialog_has_target", false)),
			"quest_id": int(snap.get("dialog_quest_id", -1)),
			"accept_label": str(snap.get("dialog_accept_label", "")),
			"decline_label": str(snap.get("dialog_decline_label", "")),
			"can_accept": bool(snap.get("dialog_can_accept", false)),
		}
	return {}


func _apply_quest_seal_style(quest_kind: String) -> void:
	if _quest_seal_frame == null or _quest_seal_lbl == null:
		return
	var k := quest_kind.to_lower()
	var kanji := "報"
	var bg := Color(0.32, 0.10, 0.09, 0.96)
	var bd := COL_GOLD_BRIGHT
	var fg := COL_GOLD_BRIGHT
	if k == "samurai":
		kanji = "武"
		bg = Color(0.36, 0.10, 0.10, 0.96)
		bd = Color(0.98, 0.78, 0.34, 1.0)
	elif k == "edoia":
		kanji = "和"
		bg = Color(0.09, 0.24, 0.22, 0.96)
		bd = Color(0.46, 0.92, 0.84, 1.0)
		fg = Color(0.95, 0.98, 0.90, 1.0)
	elif k == "sunmo":
		kanji = "孫"
		bg = Color(0.96, 0.92, 0.80, 0.98)
		bd = Color(0.92, 0.72, 0.24, 1.0)
		fg = Color(0.26, 0.16, 0.04, 1.0)
	elif k == "enterprise":
		kanji = "匠"
		bg = Color(0.24, 0.17, 0.07, 0.96)
		bd = Color(0.96, 0.80, 0.38, 1.0)
		fg = COL_GOLD_BRIGHT
	_quest_seal_lbl.text = kanji
	_quest_seal_lbl.add_theme_color_override("font_color", fg)
	_quest_seal_frame.add_theme_stylebox_override("panel", _make_lacquer_style(bg, bd, 7, 2, 2, 2))


func _refresh_quest_scroll_and_tracker(snap: Dictionary) -> void:
	if _quest_banner == null or world == null:
		return
	var dlg := _extract_local_team_dialog(snap)
	var did: int = int(dlg.get("id", -1))
	if dlg.is_empty() or (did > 0 and did == _local_dismissed_dialog_id):
		if dlg.is_empty():
			_local_dismissed_dialog_id = -1
		if _quest_banner.visible:
			_quest_banner.visible = false
		_active_dialog_id = -1
		_active_dialog_quest_id = -1
		_active_dialog_has_target = false
		_last_rendered_dialog_sig = ""
	else:
		var speaker: String = str(dlg.get("speaker", "")).strip_edges()
		var title: String = str(dlg.get("title", "")).strip_edges()
		var body: String = str(dlg.get("text", "")).strip_edges()
		var qkind: String = str(dlg.get("quest_kind", "")).strip_edges()
		var qid: int = int(dlg.get("quest_id", -1))
		var has_tgt: bool = bool(dlg.get("has_target", false))
		var tx: float = float(dlg.get("target_x", 0.0))
		var tz: float = float(dlg.get("target_z", 0.0))
		var acc_lbl: String = str(dlg.get("accept_label", "")).strip_edges()
		var dec_lbl: String = str(dlg.get("decline_label", "")).strip_edges()
		var can_acc: bool = bool(dlg.get("can_accept", false))

		_active_dialog_id = did
		_active_dialog_quest_id = qid
		_active_dialog_has_target = has_tgt
		_active_dialog_target = Vector3(tx, 0.0, tz)

		# Persist every quest dialog in the Top-Left Quest Journal so dismissing the popup NEVER loses it!
		var hist_key: String = qkind if not qkind.is_empty() else ("dlg_%d" % (qid if qid >= 0 else did))
		_journal_dialog_history[hist_key] = {
			"id": did,
			"quest_id": qid,
			"quest_kind": qkind,
			"speaker": speaker if not speaker.is_empty() else "Вестник долины",
			"title": title,
			"text": body,
			"has_target": has_tgt,
			"pos": Vector3(tx, 0.0, tz),
			"accept_label": acc_lbl,
			"can_accept": can_acc,
		}

		var sig := "%d|%s|%s|%s|%d|%d|%d" % [did, speaker, title, acc_lbl, 1 if can_acc else 0, 1 if has_tgt else 0, qid]
		if sig != _last_rendered_dialog_sig or not _quest_banner.visible:
			var was_hidden: bool = not _quest_banner.visible
			_last_rendered_dialog_sig = sig
			_apply_quest_seal_style(qkind)
			_quest_speaker_lbl.text = speaker if not speaker.is_empty() else "Вестник долины"
			_quest_speaker_lbl.visible = not _quest_speaker_lbl.text.is_empty()
			_quest_title_lbl.text = title
			_quest_body_lbl.text = body

			if not acc_lbl.is_empty() and qid >= 0:
				_quest_accept_btn.visible = true
				_quest_accept_btn.text = acc_lbl
				_quest_accept_btn.disabled = not can_acc
				if can_acc:
					_apply_button_styles(_quest_accept_btn, Color(0.11, 0.30, 0.21, 0.97), COL_GOLD_BRIGHT, 7, 1, 10, 5, false)
					_quest_accept_btn.tooltip_text = "Принять просьбу и получить награду"
				else:
					_apply_button_styles(_quest_accept_btn, Color(0.10, 0.10, 0.12, 0.84), COL_GOLD_SOFT, 7, 1, 10, 5, false)
					_quest_accept_btn.tooltip_text = "Недостаточно ресурсов для помощи"
			else:
				_quest_accept_btn.visible = false

			_quest_focus_btn.visible = has_tgt
			_quest_close_btn.text = dec_lbl if not dec_lbl.is_empty() else "Закрыть"
			_quest_banner.anchor_top = 0.0
			_quest_banner.anchor_bottom = 0.0
			_quest_banner.visible = true
			_shrink_quest_banner_height()
			call_deferred("_shrink_quest_banner_height")
			if was_hidden:
				_quest_banner.modulate.a = 0.0
				var qtw := _quest_banner.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				qtw.tween_property(_quest_banner, "modulate:a", 1.0, 0.16)

	# Collapsible «Активные задания» mini-pill (Samurai / Edoia / Active Enterprise Hunts)
	_refresh_active_quest_tracker(snap)
	_reposition_quest_tracker()


func _shrink_quest_banner_height() -> void:
	if _quest_banner == null or not is_instance_valid(_quest_banner) or not _quest_banner.visible:
		return
	var q_width: float = maxf(300.0, _quest_banner.offset_right - _quest_banner.offset_left)
	_quest_banner.anchor_top = 0.0
	_quest_banner.anchor_bottom = 0.0
	_quest_banner.custom_minimum_size = Vector2(q_width, 0.0)
	_quest_banner.size = Vector2(q_width, 0.0)
	var min_h: float = _quest_banner.get_combined_minimum_size().y
	_quest_banner.offset_bottom = _quest_banner.offset_top + min_h
	_quest_banner.size = Vector2(q_width, min_h)
	_reposition_quest_tracker()


func _refresh_active_quest_tracker(snap: Dictionary) -> void:
	if _quest_tracker_panel == null or _quest_tracker_list == null or _quest_tracker_toggle_btn == null:
		return
	var entries: Array[Dictionary] = []

	var hint_by_kind: Dictionary = {}
	var raw_hints: Variant = snap.get("quest_hints", [])
	if raw_hints is Array:
		for hv in (raw_hints as Array):
			if hv is Dictionary:
				var hd: Dictionary = hv as Dictionary
				var hk: String = str(hd.get("kind", "")).to_lower()
				if not hk.is_empty():
					hint_by_kind[hk] = hd

	# Local-player-only Fog-of-War quest discovery helper (NEVER leaks map quests at t=0 or to other multiplayer players!)
	var gs_q := get_node_or_null("/root/GameSettings")
	var reveal_all_q: bool = bool(gs_q.reveal_map) if gs_q != null else false
	var is_quest_discovered := func(qkey: String, qpos: Vector3, force_active: bool, notify_title: String) -> bool:
		if force_active or _discovered_quest_keys.has(qkey):
			_discovered_quest_keys[qkey] = true
			return true
		if world == null:
			return false
		if reveal_all_q or world._is_world_pos_explored_fog(qpos.x, qpos.z):
			_discovered_quest_keys[qkey] = true
			if world._sim_time > 0.8 and not notify_title.is_empty():
				push_toast("Новое задание обнаружено: %s!" % notify_title, COL_GOLD_BRIGHT, 5.2)
				if world.has_signal("tactical_ping"):
					world.tactical_ping.emit(qpos, "quest")
				var sm_q := get_node_or_null("/root/SoundManager")
				if sm_q != null and sm_q.has_method("play"):
					sm_q.play("ui_click", -5.0, 0.05, 180)
			return true
		return false

	# 1. Samurai's Wife Quest (available hint ONLY once discovered in local Fog of War, active assault, or escort return!)
	var sam_phase: int = int(snap.get("samurai_quest_phase", 0))
	var sam_hint: Dictionary = hint_by_kind.get("samurai", {}) as Dictionary
	var sam_pos := Vector3(float(sam_hint.get("x", 0.0)), 0.0, float(sam_hint.get("z", 0.0)))
	var sam_has_pos: bool = not sam_hint.is_empty()
	var sam_dlg: Dictionary = _journal_dialog_history.get("samurai", {}) as Dictionary
	if sam_phase == 1:
		is_quest_discovered.call("quest_samurai", sam_pos, true, "")
		entries.append({
			"key": "quest_samurai",
			"seal": "侍",
			"speaker": str(sam_dlg.get("speaker", "Бродячий Самурай")),
			"title": "Самурай: освободить жену",
			"sub": "Уничтожьте лагерь разбойников",
			"body": str(sam_dlg.get("text", "Разбойники похитили жену самурая и держат её в лесном лагере. Направьте боевой отряд и сокрушите бандитов, чтобы вызволить пленницу.")),
			"progress": "Цель: разгромить лагерь разбойников и освободить пленницу",
			"reward": "Награда: +Золото, верные самураи и +Карма Кицунэ",
			"col": Color(0.98, 0.78, 0.38),
			"pos": sam_pos if sam_has_pos else (sam_dlg.get("pos", Vector3.ZERO) as Vector3),
			"has_pos": sam_has_pos or bool(sam_dlg.get("has_target", false)),
			"accept_qid": int(sam_dlg.get("quest_id", -1)),
			"accept_label": str(sam_dlg.get("accept_label", "")),
			"can_accept": bool(sam_dlg.get("can_accept", false)),
		})
	elif sam_phase == 2:
		is_quest_discovered.call("quest_samurai", sam_pos, true, "")
		entries.append({
			"key": "quest_samurai",
			"seal": "侍",
			"speaker": str(sam_dlg.get("speaker", "Бродячий Самурай")),
			"title": "Самурай: вернуть пленницу",
			"sub": "Проводите жену к дому самурая",
			"body": "Пленница освобождена из плена разбойников! Проводите её обратно к хижине самурая, чтобы завершить поручение и получить награду.",
			"progress": "Цель: сопроводить освобождённую жену к дому самурая",
			"reward": "Награда: +Золото, союзные воины и +Карма Кицунэ",
			"col": Color(0.46, 0.94, 0.62),
			"pos": sam_pos if sam_has_pos else (sam_dlg.get("pos", Vector3.ZERO) as Vector3),
			"has_pos": sam_has_pos or bool(sam_dlg.get("has_target", false)),
		})
	elif sam_phase == 0 and sam_has_pos and not bool(sam_hint.get("completed", false)):
		if is_quest_discovered.call("quest_samurai", sam_pos, false, "Самурай: просьба о помощи"):
			entries.append({
				"key": "quest_samurai",
				"seal": "侍",
				"speaker": str(sam_dlg.get("speaker", "Весть из долины")),
				"title": "Самурай: просьба о помощи",
				"sub": "Посетите хижину самурая",
				"body": str(sam_dlg.get("text", "У одинокой хижины в долине ждёт самурай, чью жену похитили разбойники. Подойдите любым воином, чтобы узнать подробности задания.")),
				"progress": "Доступно: подойдите к хижине самурая на карте",
				"reward": "Награда: +Золото, самураи и +Карма Кицунэ",
				"col": Color(0.95, 0.84, 0.56),
				"pos": sam_pos,
				"has_pos": true,
				"accept_qid": int(sam_dlg.get("quest_id", -1)),
				"accept_label": str(sam_dlg.get("accept_label", "")),
				"can_accept": bool(sam_dlg.get("can_accept", false)),
			})

	# 2. Edoia & Shumon Quest (revealed ONLY once discovered in local Fog of War!)
	var edo_phase: int = int(snap.get("edoia_quest_phase", 0))
	var edo_hint: Dictionary = hint_by_kind.get("edoia", {}) as Dictionary
	var edo_pos := Vector3(float(edo_hint.get("x", 0.0)), 0.0, float(edo_hint.get("z", 0.0)))
	var edo_has_pos: bool = not edo_hint.is_empty()
	var edo_dlg: Dictionary = _journal_dialog_history.get("edoia", {}) as Dictionary
	if edo_phase == 1:
		is_quest_discovered.call("quest_edoia", edo_pos, true, "")
		entries.append({
			"key": "quest_edoia",
			"seal": "恵",
			"speaker": str(edo_dlg.get("speaker", "Старейшина племени Эдуя")),
			"title": "Эдуя: разгромить Шумонов",
			"sub": "Уничтожьте стойбище кочевников",
			"body": str(edo_dlg.get("text", "Кочевники Шумонов разоряют земли мирного племени Эдуя. Сокрушите их враждебное стойбище, чтобы заслужить величайшее благословение Богини Суньмо.")),
			"progress": "Цель: полностью уничтожить стойбище племени Шумонов",
			"reward": "Награда: открывает «Дар Суньмо» [U] — 30с перемирия на всей карте",
			"col": Color(0.44, 0.92, 0.88),
			"pos": edo_pos if edo_has_pos else (edo_dlg.get("pos", Vector3.ZERO) as Vector3),
			"has_pos": edo_has_pos or bool(edo_dlg.get("has_target", false)),
			"accept_qid": int(edo_dlg.get("quest_id", -1)),
			"accept_label": str(edo_dlg.get("accept_label", "")),
			"can_accept": bool(edo_dlg.get("can_accept", false)),
		})
	elif edo_phase == 2:
		is_quest_discovered.call("quest_edoia", edo_pos, true, "")
		entries.append({
			"key": "quest_edoia",
			"seal": "恵",
			"speaker": str(edo_dlg.get("speaker", "Племя Эдуя")),
			"title": "Эдуя: забрать Дар Суньмо",
			"sub": "Вернитесь в город племени Эдуя",
			"body": "Шумоны разгромлены! Приведите любого воина в поселение племени Эдуя, чтобы принять Дар Богини Суньмо.",
			"progress": "Цель: вернуться в город племени Эдуя за благословением",
			"reward": "Награда: «Дар Богини Суньмо» [U] (30с священного перемирия)",
			"col": Color(1.0, 0.93, 0.60),
			"pos": edo_pos if edo_has_pos else (edo_dlg.get("pos", Vector3.ZERO) as Vector3),
			"has_pos": edo_has_pos or bool(edo_dlg.get("has_target", false)),
		})
	elif edo_phase == 0 and edo_has_pos and not bool(edo_hint.get("completed", false)):
		if is_quest_discovered.call("quest_edoia", edo_pos, false, "Племя Эдуя: зов о помощи"):
			entries.append({
				"key": "quest_edoia",
				"seal": "恵",
				"speaker": str(edo_dlg.get("speaker", "Слух о племени Эдуя")),
				"title": "Племя Эдуя: зов о помощи",
				"sub": "Посетите поселение племени Эдуя",
				"body": str(edo_dlg.get("text", "На границах долины мирное племя Эдуя ищет защитника против набегов кочевников Шумонов. Направьте разведчика к их городу.")),
				"progress": "Доступно: найдите и посетите город племени Эдуя",
				"reward": "Награда: «Дар Богини Суньмо» [U] и +Карма Кицунэ",
				"col": Color(0.56, 0.90, 0.86),
				"pos": edo_pos,
				"has_pos": true,
			})

	# 3. Neutral Enterprises — ONLY appear as this local player discovers them through Fog of War!
	var raw_ents: Variant = snap.get("enterprises", [])
	if raw_ents is Array:
		for ev in (raw_ents as Array):
			if not (ev is Dictionary):
				continue
			var ed: Dictionary = ev as Dictionary
			var eid: int = int(ed.get("id", -1))
			var st: int = int(ed.get("status", 0))
			var ekind: int = int(ed.get("kind", 0))
			if st == 2 or st == 3:
				continue
			var ename: String = str(ed.get("name", "Мирное предприятие"))
			var ent_pos := Vector3(float(ed.get("x", 0.0)), 0.0, float(ed.get("z", 0.0)))
			if not is_quest_discovered.call("ent_%d" % eid, ent_pos, st == 1, ename):
				continue
			var edesc: String = str(ed.get("desc", "")).strip_edges()
			var task_k: String = str(ed.get("task_kind", "")).to_lower()
			var th_alive: int = int(ed.get("threats_alive", 0))
			var is_bandits: bool = bool(ed.get("threats_are_bandits", false))
			var req_w: int = int(ed.get("req_wood", 0))
			var req_f: int = int(ed.get("req_food", 0))
			var req_s: int = int(ed.get("req_stone", 0))
			var req_g: int = int(ed.get("req_gold", 0))
			var res_ru := "дерева" if ekind == 0 else ("золота" if ekind == 1 else "риса")
			var seal_ch := "林" if ekind == 0 else ("金" if ekind == 1 else "牧")
			var thr_pos := Vector3(float(ed.get("threat_x", ent_pos.x)), 0.0, float(ed.get("threat_z", ent_pos.z)))

			var sub_txt := ""
			var prog_txt := ""
			var body_txt := edesc
			var col_e := Color(0.95, 0.80, 0.44)
			var focus_p := ent_pos

			if st == 1 and th_alive > 0:
				var foe_ru := "разбойников" if is_bandits else "волков"
				sub_txt = "Угроза (%s) · осталось: %d" % [foe_ru, th_alive]
				prog_txt = "Цель: уничтожить %s у предприятия (осталось: %d)" % [foe_ru, th_alive]
				if body_txt.is_empty():
					body_txt = "На «%s» напали %s! Разгромите угрозу, чтобы рабочие вернулись к труду и заключили союз с вашим кланом." % [ename, foe_ru]
				col_e = Color(0.98, 0.58, 0.34)
				focus_p = thr_pos
			elif task_k.contains("wolf") or task_k.contains("bandit") or task_k.contains("hunt") or task_k.contains("clear"):
				var foe_ru2 := "разбойники захватили заложников" if (is_bandits or task_k.contains("bandit")) else "стая волков терроризирует рабочих"
				sub_txt = "Требуется защита · клик по зданию"
				prog_txt = "Доступно: %s · выберите здание, чтобы принять поручение" % foe_ru2
				if body_txt.is_empty():
					body_txt = "Мирное предприятие «%s» просит защиты — %s. Помогите им, и оно будет бесплатно поставлять ресурсы вашему клану." % [ename, foe_ru2]
				col_e = Color(0.96, 0.74, 0.40)
			else:
				var req_parts := PackedStringArray()
				if req_w > 0:
					req_parts.append("%d дерева" % req_w)
				if req_f > 0:
					req_parts.append("%d риса" % req_f)
				if req_s > 0:
					req_parts.append("%d камня" % req_s)
				if req_g > 0:
					req_parts.append("%d золота" % req_g)
				var req_str := ", ".join(req_parts)
				sub_txt = ("Нужно: %s" % req_str) if not req_str.is_empty() else "Требуется помощь / ремонт"
				prog_txt = ("Цель: выберите предприятие и передайте %s" % req_str) if not req_str.is_empty() else "Цель: помогите с восстановлением после бури"
				if body_txt.is_empty():
					body_txt = "Мирное предприятие «%s» нуждается в помощи с восстановлением и поставками. Поддержите мастеров, чтобы получить верного союзника." % ename
				col_e = Color(0.86, 0.84, 0.56)

			entries.append({
				"key": "ent_%d" % eid,
				"seal": seal_ch,
				"speaker": "Мирное предприятие",
				"title": ename,
				"sub": sub_txt,
				"body": body_txt,
				"progress": prog_txt,
				"reward": "Награда: союз предприятия (+35%% добычи %s и регулярные поставки)" % res_ru,
				"col": col_e,
				"pos": focus_p,
				"has_pos": true,
			})

	# 4. Storm-Damaged Peasant Hamlets (bldg_flags bit 128 = IsStormDamaged!)
	var bids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
	var bflags: PackedInt32Array = snap.get("bldg_flags", PackedInt32Array())
	var bhps: PackedFloat32Array = snap.get("bldg_hp", PackedFloat32Array())
	var bmhps: PackedFloat32Array = snap.get("bldg_max_hp", PackedFloat32Array())
	var bpos: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var storm_count: int = 0
	var storm_hp_sum: float = 0.0
	var storm_mhp_sum: float = 0.0
	var storm_pos := Vector3.ZERO
	for bi in range(mini(bids.size(), mini(bflags.size(), mini(bhps.size(), mini(bmhps.size(), bpos.size()))))):
		if (bflags[bi] & 128) != 0 and bmhps[bi] > 1.0 and bhps[bi] < bmhps[bi] * 0.99:
			if storm_count == 0:
				storm_pos = bpos[bi]
			storm_count += 1
			storm_hp_sum += maxf(0.0, bhps[bi])
			storm_mhp_sum += bmhps[bi]
	if storm_count > 0 and is_quest_discovered.call("storm_hamlet", storm_pos, false, "Пострадавшая деревня"):
		var rep_pct: int = clampi(int(round((storm_hp_sum / maxf(1.0, storm_mhp_sum)) * 100.0)), 0, 99)
		entries.append({
			"key": "storm_hamlet",
			"seal": "嵐",
			"speaker": "Крестьянская деревня",
			"title": "Пострадавшая деревня (%d)" % storm_count,
			"sub": "Ремонт: %d%% · отправьте крестьян ПКМ" % rep_pct,
			"body": "Сильная буря повредила крыши и стены мирной крестьянской деревни. Отправьте своих крестьян (ПКМ по повреждённым постройкам), чтобы починить дома жителей.",
			"progress": "Прогресс ремонта: %d%% (повреждённых построек: %d)" % [rep_pct, storm_count],
			"reward": "Награда: +Карма Кицунэ и дары благодарных крестьян",
			"col": Color(0.56, 0.84, 0.98),
			"pos": storm_pos,
			"has_pos": true,
		})

	# 5. Any dismissed/saved custom quest dialogs not already covered above
	for hkey in _journal_dialog_history.keys():
		var hks: String = str(hkey)
		if hks == "samurai" or hks == "edoia":
			continue
		var hdlg: Dictionary = _journal_dialog_history[hkey] as Dictionary
		var htitle: String = str(hdlg.get("title", "")).strip_edges()
		if htitle.is_empty():
			continue
		entries.append({
			"key": "dlg_%s" % hks,
			"seal": "報",
			"speaker": str(hdlg.get("speaker", "Вестник долины")),
			"title": htitle,
			"sub": "Свиток поручения · нажмите для чтения",
			"body": str(hdlg.get("text", "")),
			"progress": "Событие долины · доступно для прочтения в любое время",
			"reward": "Награда: зависит от решения клана",
			"col": COL_GOLD_BRIGHT,
			"pos": hdlg.get("pos", Vector3.ZERO) as Vector3,
			"has_pos": bool(hdlg.get("has_target", false)),
			"accept_qid": int(hdlg.get("quest_id", -1)),
			"accept_label": str(hdlg.get("accept_label", "")),
			"can_accept": bool(hdlg.get("can_accept", false)),
		})

	# 6. Sacred Torii Strategic Control — revealed ONLY once this local player discovers at least one Sacred Site on the map!
	var raw_sites: Variant = snap.get("sacred_sites", [])
	var torii_total: int = 0
	var torii_owned: int = 0
	var torii_discovered_any: bool = _discovered_quest_keys.has("sacred_torii")
	var first_torii_pos := Vector3.ZERO
	if raw_sites is Array and not (raw_sites as Array).is_empty():
		var sarr := raw_sites as Array
		torii_total = sarr.size()
		for sv in sarr:
			if sv is Dictionary:
				var sd: Dictionary = sv as Dictionary
				var sp_t := Vector3(float(sd.get("x", 0.0)), 0.0, float(sd.get("z", 0.0)))
				if int(sd.get("owner_team", -1)) == world.local_team:
					torii_owned += 1
				if is_quest_discovered.call("sacred_torii", sp_t, torii_owned > 0, "Священные Тории"):
					torii_discovered_any = true
					if first_torii_pos == Vector3.ZERO:
						first_torii_pos = sp_t
		if torii_discovered_any:
			entries.append({
				"key": "sacred_torii",
				"seal": "鳥",
				"speaker": "Святыни Ками но Куни",
				"title": "Священные Тории (%d/%d)" % [torii_owned, torii_total],
				"sub": "Захвачено %d/%d · +%.1f Зо/с, +%.2f Дух/с" % [torii_owned, torii_total, float(torii_owned) * 1.5, float(torii_owned) * 0.35],
				"body": "Священные врата Тории хранят силу богов долины. Подведите боевые отряды к кругу Тории, чтобы захватить святилище и получать постоянный приток Золота и Духа Ками.",
				"progress": "Под контролем клана: %d из %d святилищ" % [torii_owned, torii_total],
				"reward": "Доход: +1.5 Золота/с и +1.15 Духа/с за каждое Святилище Тории",
				"col": Color(0.99, 0.72, 0.56) if torii_owned < torii_total else COL_GOLD_BRIGHT,
				"pos": first_torii_pos,
				"has_pos": first_torii_pos != Vector3.ZERO,
				"is_torii": true,
			})

	if entries.is_empty():
		_quest_tracker_panel.visible = false
		_close_quest_journal_detail()
		_quest_tracker_sig = ""
		return

	_quest_tracker_panel.visible = true
	_quest_detail_entries.clear()
	for e in entries:
		_quest_detail_entries[str(e["key"])] = e

	# Live-refresh open Quest Detail Scroll if selected quest still exists
	if _quest_detail_panel != null and _quest_detail_panel.visible and not _quest_detail_selected_key.is_empty():
		if _quest_detail_entries.has(_quest_detail_selected_key):
			_populate_quest_detail_view(_quest_detail_entries[_quest_detail_selected_key] as Dictionary)
		else:
			_close_quest_journal_detail()

	var sig_parts := PackedStringArray([str(1 if _quest_tracker_expanded else 0), _quest_detail_selected_key])
	for e in entries:
		sig_parts.append("%s:%s:%s" % [str(e["key"]), str(e["title"]), str(e["sub"])])
	var new_sig := "|".join(sig_parts)
	if new_sig == _quest_tracker_sig:
		return
	_quest_tracker_sig = new_sig

	var hdr_txt := "Свиток заданий · 任務 (%d) %s" % [entries.size(), "▾" if _quest_tracker_expanded else "▸"]
	if _quest_tracker_hdr_lbl != null:
		_quest_tracker_hdr_lbl.text = hdr_txt
	else:
		_quest_tracker_toggle_btn.text = hdr_txt
	if _quest_tracker_scroll != null:
		_quest_tracker_scroll.visible = _quest_tracker_expanded
	for c in _quest_tracker_list.get_children():
		c.queue_free()

	for e in entries:
		var ekey: String = str(e["key"])
		var is_sel: bool = (_quest_detail_panel != null and _quest_detail_panel.visible and _quest_detail_selected_key == ekey)
		var raw_c: Color = e.get("col", COL_GOLD_BRIGHT) as Color
		# Harmonize into cohesive Edo lacquer mineral pigments (vermilion / antique gold / soft jade — zero harsh neon!)
		var seal_col: Color = COL_GOLD_BRIGHT
		var title_col: Color = Color(0.965, 0.875, 0.620, 1.0)
		if raw_c.r > 0.78 and raw_c.g < 0.56:
			seal_col = Color(0.86, 0.28, 0.22, 1.0) # Edo Vermilion
			title_col = Color(0.98, 0.78, 0.66, 1.0)
		elif raw_c.g > 0.74 and raw_c.r < 0.60:
			seal_col = Color(0.46, 0.78, 0.56, 1.0) # Soft Celadon Jade
			title_col = Color(0.84, 0.94, 0.82, 1.0)

		var row_btn := Button.new()
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.custom_minimum_size = Vector2(0.0, 42.0)
		row_btn.clip_contents = true
		var row_bg := Color(0.148, 0.118, 0.094, 0.97) if is_sel else Color(0.105, 0.088, 0.082, 0.94)
		var row_bd := COL_GOLD_BRIGHT if is_sel else Color(0.80, 0.65, 0.36, 0.44)
		_apply_button_styles(row_btn, row_bg, row_bd, 5, 2 if is_sel else 1, 8, 4, is_sel)

		var rhb := HBoxContainer.new()
		rhb.set_anchors_preset(Control.PRESET_FULL_RECT)
		rhb.offset_left = 8.0
		rhb.offset_right = -8.0
		rhb.offset_top = 4.0
		rhb.offset_bottom = -4.0
		rhb.add_theme_constant_override("separation", 7)
		rhb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_btn.add_child(rhb)

		# Crisp vermilion/gold/jade lacquer seal diamond (◆) — replaces harsh thin neon vertical stripe!
		var seal_dot := Label.new()
		seal_dot.text = "◆"
		seal_dot.custom_minimum_size = Vector2(14.0, 0.0)
		seal_dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		seal_dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		seal_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		JapaneseUiTheme.style_ui_bold_label(seal_dot, 11, seal_col)
		rhb.add_child(seal_dot)

		var rvb := VBoxContainer.new()
		rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rvb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rvb.add_theme_constant_override("separation", 1)
		rvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rhb.add_child(rvb)

		var tl := Label.new()
		tl.text = str(e["title"])
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.clip_text = true
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		JapaneseUiTheme.style_ui_bold_label(tl, 12, title_col)
		rvb.add_child(tl)

		var sl := Label.new()
		sl.text = str(e["sub"])
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.clip_text = true
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.80, 0.75, 0.66, 0.92))
		rvb.add_child(sl)

		_bind_smart_tooltip(row_btn, {
			"title": str(e["title"]),
			"icon": "ic_scroll.png",
			"body": "%s\nНажмите, чтобы открыть полный свиток задания и показать цель на карте." % str(e["sub"]),
		})
		var cap_ekey: String = ekey
		row_btn.pressed.connect(func() -> void:
			_toggle_quest_journal_detail(cap_ekey)
			_play_click()
		)
		_quest_tracker_list.add_child(row_btn)

	_reposition_quest_tracker()


func _toggle_quest_journal_detail(entry_key: String) -> void:
	if _quest_detail_panel == null:
		return
	if _quest_detail_panel.visible and _quest_detail_selected_key == entry_key:
		_close_quest_journal_detail()
		return
	if not _quest_detail_entries.has(entry_key):
		return
	_quest_detail_selected_key = entry_key
	var entry: Dictionary = _quest_detail_entries[entry_key] as Dictionary
	_populate_quest_detail_view(entry)
	_quest_detail_panel.visible = true
	_quest_detail_panel.reset_size()
	var det_w: float = maxf(308.0, _quest_detail_panel.offset_right - _quest_detail_panel.offset_left)
	var det_h: float = _quest_detail_panel.get_combined_minimum_size().y
	_quest_detail_panel.offset_bottom = _quest_detail_panel.offset_top + det_h
	_quest_detail_panel.size = Vector2(det_w, det_h)
	_quest_tracker_sig = ""


func _populate_quest_detail_view(entry: Dictionary) -> void:
	if _quest_detail_panel == null:
		return
	_quest_detail_seal_lbl.text = str(entry.get("seal", "任"))
	_quest_detail_speaker_lbl.text = str(entry.get("speaker", "Поручение долины"))
	_quest_detail_title_lbl.text = str(entry.get("title", "Задание"))
	_quest_detail_body_lbl.text = str(entry.get("body", ""))
	_quest_detail_progress_lbl.text = str(entry.get("progress", entry.get("sub", "")))
	_quest_detail_reward_lbl.text = str(entry.get("reward", ""))
	_quest_detail_reward_lbl.visible = not _quest_detail_reward_lbl.text.is_empty()

	_quest_detail_has_pos = bool(entry.get("has_pos", false))
	_quest_detail_active_pos = entry.get("pos", Vector3.ZERO) as Vector3
	_quest_detail_is_torii = bool(entry.get("is_torii", false))
	_quest_detail_focus_btn.visible = _quest_detail_has_pos or _quest_detail_is_torii

	var acc_qid: int = int(entry.get("accept_qid", -1))
	var acc_lbl: String = str(entry.get("accept_label", "")).strip_edges()
	var can_acc: bool = bool(entry.get("can_accept", false))
	_quest_detail_accept_qid = acc_qid
	if acc_qid >= 0 and not acc_lbl.is_empty():
		_quest_detail_accept_btn.visible = true
		_quest_detail_accept_btn.text = acc_lbl
		_quest_detail_accept_btn.disabled = not can_acc
	else:
		_quest_detail_accept_btn.visible = false


func _close_quest_journal_detail() -> void:
	_quest_detail_selected_key = ""
	if _quest_detail_panel != null and _quest_detail_panel.visible:
		_quest_detail_panel.visible = false
	_quest_tracker_sig = ""


func _reposition_quest_tracker() -> void:
	if _quest_banner != null and _quest_banner.visible:
		var q_min_h: float = _quest_banner.get_combined_minimum_size().y
		if q_min_h > 40.0 and absf(_quest_banner.size.y - q_min_h) > 2.0:
			_quest_banner.offset_bottom = _quest_banner.offset_top + q_min_h
			_quest_banner.size.y = q_min_h
	if _quest_tracker_panel != null and _quest_tracker_panel.visible:
		if _quest_tracker_scroll != null and _quest_tracker_list != null:
			var max_sh: float = float(_quest_tracker_scroll.get_meta("_max_scroll_h", 190.0))
			if _quest_tracker_expanded:
				var list_h: float = _quest_tracker_list.get_combined_minimum_size().y
				var target_sh: float = clampf(list_h + 2.0, 42.0, max_sh)
				if absf(_quest_tracker_scroll.custom_minimum_size.y - target_sh) > 1.5:
					_quest_tracker_scroll.custom_minimum_size = Vector2(0.0, target_sh)
			else:
				_quest_tracker_scroll.custom_minimum_size = Vector2(0.0, 0.0)
		var j_w: float = 284.0
		var j_h: float = _quest_tracker_panel.get_combined_minimum_size().y
		_quest_tracker_panel.offset_left = 12.0
		_quest_tracker_panel.offset_right = 12.0 + j_w
		_quest_tracker_panel.offset_top = 66.0
		_quest_tracker_panel.offset_bottom = 66.0 + j_h
		_quest_tracker_panel.size = Vector2(j_w, j_h)
	if _quest_detail_panel != null and _quest_detail_panel.visible:
		var d_w: float = maxf(308.0, _quest_detail_panel.offset_right - _quest_detail_panel.offset_left)
		var d_h: float = _quest_detail_panel.get_combined_minimum_size().y
		if d_h > 40.0 and absf(_quest_detail_panel.size.y - d_h) > 2.0:
			_quest_detail_panel.offset_bottom = _quest_detail_panel.offset_top + d_h
			_quest_detail_panel.size = Vector2(d_w, d_h)


func _on_quest_accept_pressed() -> void:
	if _active_dialog_quest_id < 0:
		return
	_cmd_accept_quest(_active_dialog_quest_id)
	_play_click()


func _on_quest_focus_pressed() -> void:
	if _active_dialog_has_target and cam_input != null:
		cam_input.jump_to_world(_active_dialog_target)
		_play_click()


func _on_quest_close_pressed() -> void:
	var did: int = _active_dialog_id
	if did > 0:
		_local_dismissed_dialog_id = did
	_cmd_dismiss_dialog(did)
	if _quest_banner != null:
		_quest_banner.visible = false
	_last_rendered_dialog_sig = ""
	_reposition_quest_tracker()
	_play_click()


# --- Goddess Sunmo Ability UI («Дар Суньмо · 孫母の恵み» [U]) & Global Ceasefire Banner ---

func _try_cast_sunmo_gift() -> void:
	if world == null:
		return
	var lp := world.get_local_player_dict()
	var snap: Dictionary = world.latest_snapshot
	var unlocked: bool = bool(lp.get("sunmo_unlocked", false)) or _is_training_mode()
	var cd: float = float(lp.get("sunmo_cd", 0.0))
	var peace: float = float(snap.get("sunmo_peace_timer", 0.0))
	if not unlocked:
		push_toast("Дар Суньмо заблокирован — помогите племени Эдуя разгромить Шумонов!", COL_GOLD_BRIGHT, 3.6)
		_play_click()
		return
	if peace > 0.05:
		push_toast("Священное перемирие Суньмо уже активно (%dс)" % int(ceil(peace)), Color(1.0, 0.94, 0.72), 2.5)
		_play_click()
		return
	if cd > 0.05:
		push_toast("Дар Суньмо восстанавливается: осталось %dс" % int(ceil(cd)), COL_GOLD_BRIGHT, 2.5)
		_play_click()
		return
	_cmd_cast_sunmo_gift()
	_play_click()


func _refresh_sunmo_ui(lp: Dictionary, snap: Dictionary) -> void:
	var unlocked: bool = bool(lp.get("sunmo_unlocked", false)) or _is_training_mode()
	var cd: float = maxf(0.0, float(lp.get("sunmo_cd", 0.0)))
	var peace: float = maxf(0.0, float(snap.get("sunmo_peace_timer", 0.0)))
	var peace_active: bool = peace > 0.05

	# 1. Global Sunmo Ceasefire Top Banner (visible to ALL players — never overlaps calligraphy callout!)
	if _sunmo_peace_banner != null and _sunmo_peace_lbl != null:
		_sunmo_peace_banner.visible = peace_active
		if peace_active:
			_sunmo_peace_lbl.text = "「孫母」 ДАР БОГИНИ СУНЬМО · СВЯЩЕННОЕ ПЕРЕМИРИЕ · %dс" % maxi(1, int(ceil(peace)))
	_prev_sunmo_peace_active = peace_active

	# 2. Dedicated Goddess Sunmo Medallion [U] beside the 4 Celestial Brush powers
	if _sunmo_btn == null or _sunmo_status_lbl == null or _sunmo_name_lbl == null:
		return

	if not unlocked:
		_sunmo_btn.disabled = true
		_sunmo_btn.modulate = Color(0.56, 0.52, 0.48, 0.74)
		if _sunmo_ring_rect != null:
			_sunmo_ring_rect.modulate = Color(0.66, 0.58, 0.42, 0.75)
		if _sunmo_sweep_ctrl != null and _sunmo_sweep_ctrl.has_method("set_ratio"):
			_sunmo_sweep_ctrl.call("set_ratio", 0.0)
		_sunmo_name_lbl.text = "Суньмо"
		_sunmo_name_lbl.add_theme_color_override("font_color", COL_MUTED)
		_sunmo_status_lbl.text = "Закрыт"
		_sunmo_status_lbl.add_theme_color_override("font_color", Color(0.62, 0.56, 0.48, 0.90))
		_bind_smart_tooltip(_sunmo_btn, {
			"title": "Дар Суньмо",
			"kanji": "孫母の恵み",
			"hotkey": "U",
			"cd": 180,
			"status": "Заблокировано",
			"status_col": COL_MUTED,
			"body": "Помогите племени Эдуя разгромить кочевников Шумонов. На 30с останавливает все сражения на карте.",
		})
	elif peace_active:
		_sunmo_btn.disabled = true
		_sunmo_btn.modulate = Color(1.16, 1.12, 0.96, 1.0)
		if _sunmo_ring_rect != null:
			_sunmo_ring_rect.modulate = Color(1.0, 0.96, 0.78, 1.0)
		if _sunmo_sweep_ctrl != null and _sunmo_sweep_ctrl.has_method("set_ratio"):
			_sunmo_sweep_ctrl.call("set_ratio", clampf(peace / 30.0, 0.0, 1.0))
		_sunmo_name_lbl.text = "Суньмо [U]"
		_sunmo_name_lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.82))
		_sunmo_status_lbl.text = "Мир %dс" % maxi(1, int(ceil(peace)))
		_sunmo_status_lbl.add_theme_color_override("font_color", Color(0.99, 0.93, 0.60))
		_bind_smart_tooltip(_sunmo_btn, {
			"title": "Дар Суньмо",
			"kanji": "孫母の恵み",
			"hotkey": "U",
			"cd": 180,
			"status": "Священное перемирие активно · %dс" % maxi(1, int(ceil(peace))),
			"status_col": Color(0.99, 0.93, 0.60),
			"body": "Все сражения на карте приостановлены на время действия Дара Богини Суньмо.",
		})
	elif cd > 0.05:
		_sunmo_btn.disabled = true
		_sunmo_btn.modulate = Color(0.68, 0.64, 0.62, 0.82)
		if _sunmo_ring_rect != null:
			_sunmo_ring_rect.modulate = Color(0.84, 0.72, 0.42, 0.85)
		if _sunmo_sweep_ctrl != null and _sunmo_sweep_ctrl.has_method("set_ratio"):
			_sunmo_sweep_ctrl.call("set_ratio", clampf(cd / 180.0, 0.0, 1.0))
		_sunmo_name_lbl.text = "Суньмо"
		_sunmo_name_lbl.add_theme_color_override("font_color", COL_IVORY)
		_sunmo_status_lbl.text = "%dс" % maxi(1, int(ceil(cd)))
		_sunmo_status_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		_bind_smart_tooltip(_sunmo_btn, {
			"title": "Дар Суньмо",
			"kanji": "孫母の恵み",
			"hotkey": "U",
			"cd": 180,
			"status": "Перезарядка: %dс" % maxi(1, int(ceil(cd))),
			"status_col": COL_GOLD_BRIGHT,
			"body": "На 30с останавливает все сражения на карте. Восстанавливается 3 минуты.",
		})
	else:
		_sunmo_btn.disabled = false
		_sunmo_btn.modulate = Color.WHITE
		if _sunmo_ring_rect != null:
			_sunmo_ring_rect.modulate = Color(1.0, 0.94, 0.72, 1.0)
		if _sunmo_sweep_ctrl != null and _sunmo_sweep_ctrl.has_method("set_ratio"):
			_sunmo_sweep_ctrl.call("set_ratio", 0.0)
		_sunmo_name_lbl.text = "Суньмо [U]"
		_sunmo_name_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.80))
		_sunmo_status_lbl.text = "Готов"
		_sunmo_status_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.56))
		_bind_smart_tooltip(_sunmo_btn, {
			"title": "Дар Суньмо",
			"kanji": "孫母の恵み",
			"hotkey": "U",
			"cd": 180,
			"status": "Готов к применению!",
			"status_col": Color(0.46, 0.94, 0.64),
			"body": "Нажмите [U] или кликните, чтобы на 30с остановить все сражения на карте.",
		})


func _make_sunmo_lotus_texture() -> ImageTexture:
	if _sunmo_tex_cache != null:
		return _sunmo_tex_cache

	# Hand-crafted 128x128 Edo temple lacquer & golden-ivory 8-petal Lotus Seal of Goddess Sunmo
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5, sz * 0.5)
	var bg_deep := Color(0.088, 0.078, 0.068, 1.0)
	var gold_halo := Color(0.97, 0.82, 0.36, 1.0)
	var ivory_petal := Color(0.995, 0.968, 0.875, 1.0)
	var jade_accent := Color(0.38, 0.86, 0.76, 1.0)

	for y in range(sz):
		for x in range(sz):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - c
			var r := p.length()
			var ang := atan2(p.y, p.x)
			var col := bg_deep

			# Warm celestial temple ivory-gold aura
			var halo_t := clampf(1.0 - r / 60.0, 0.0, 1.0)
			col = col.lerp(Color(0.46, 0.36, 0.16, 1.0), halo_t * halo_t * 0.82)

			# Outer peace sanctuary ring (thin burnished gold + soft jade sheen)
			var ring_d := absf(r - 48.0)
			if ring_d < 2.6:
				var raa := clampf((2.6 - ring_d) / 2.6, 0.0, 1.0)
				col = col.lerp(gold_halo, raa * 0.92)

			# 8-petal sacred lotus blossom
			var petal_wave := absf(cos(ang * 4.0))
			var petal_r := 18.0 + 28.0 * pow(petal_wave, 0.65)
			if r <= petal_r and r >= 10.0:
				var paa := clampf((petal_r - r) * 0.55, 0.0, 1.0)
				var inner_f := clampf((r - 12.0) / 34.0, 0.0, 1.0)
				var pcol := gold_halo.lerp(ivory_petal, clampf(inner_f * 1.15, 0.0, 1.0))
				# Delicate jade tip sheen
				if inner_f > 0.78:
					pcol = pcol.lerp(jade_accent, (inner_f - 0.78) * 1.1)
				col = col.lerp(pcol, paa * 0.96)

			# Inner radiant golden seed-heart
			if r < 14.5:
				var core_aa := clampf((14.5 - r) * 0.85, 0.0, 1.0)
				var ct := clampf(r / 14.0, 0.0, 1.0)
				var ccol := Color(1.0, 0.99, 0.92, 1.0).lerp(gold_halo, ct * 0.75)
				col = col.lerp(ccol, core_aa)

			img.set_pixel(x, y, col)

	_sunmo_tex_cache = ImageTexture.create_from_image(img)
	return _sunmo_tex_cache


# --- Safe Decoupled Wave 2A Contract Accessors (with Snapshot Fallbacks) ---

func _on_entity_inspected(_entity_type: String, _entity_id: int) -> void:
	_mixed_show_orders = false
	_cancel_hud_target_mode()
	_refresh_selection_and_commands(true)


func _get_selected_entity_type() -> String:
	if world == null:
		return ""
	var raw: Variant = world.get("selected_entity_type")
	return str(raw) if raw != null else ""


func _get_selected_entity_id() -> int:
	if world == null:
		return -1
	var raw: Variant = world.get("selected_entity_id")
	return int(raw) if raw != null else -1


func _get_enterprise_for_building_safe(bid: int) -> Dictionary:
	if world == null or bid < 0:
		return {}
	if world.has_method("get_enterprise_for_building"):
		var raw: Variant = world.call("get_enterprise_for_building", bid)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return raw as Dictionary
	var snap: Dictionary = world.latest_snapshot
	var ents: Variant = snap.get("enterprises", [])
	if not (ents is Array) or (ents as Array).is_empty():
		return {}
	# Match by main building_id directly
	for ev in (ents as Array):
		if ev is Dictionary and int((ev as Dictionary).get("building_id", -1)) == bid:
			return ev as Dictionary
	# Match via bldg_enterprise_ids (handles helper houses attached to an enterprise)
	var bids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
	var beids: PackedInt32Array = snap.get("bldg_enterprise_ids", PackedInt32Array())
	if beids.size() == bids.size():
		var idx: int = bids.find(bid)
		if idx >= 0 and beids[idx] >= 0:
			return _get_enterprise_by_id_safe(beids[idx])
	return {}


func _get_enterprise_by_id_safe(eid: int) -> Dictionary:
	if world == null or eid < 0:
		return {}
	if world.has_method("get_enterprise_by_id"):
		var raw: Variant = world.call("get_enterprise_by_id", eid)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return raw as Dictionary
	var ents: Variant = world.latest_snapshot.get("enterprises", [])
	if ents is Array:
		for ev in (ents as Array):
			if ev is Dictionary and int((ev as Dictionary).get("id", -1)) == eid:
				return ev as Dictionary
	return {}


func _load_any_icon_safe(icon_path: String, fallback_path: String = "icons/age_sengoku.png") -> Texture2D:
	if not icon_path.is_empty():
		if icon_path.begins_with("ico_res_"):
			var rtex := JapaneseUiTheme.load_ui_tex(icon_path)
			if rtex != null:
				return rtex
		var tex := _load_icon(icon_path)
		if tex != null:
			return tex
		var uitex := JapaneseUiTheme.load_ui_tex(icon_path)
		if uitex != null:
			return uitex
	if not fallback_path.is_empty():
		if fallback_path.begins_with("ico_res_"):
			var ftex := JapaneseUiTheme.load_ui_tex(fallback_path)
			if ftex != null:
				return ftex
		return _load_icon(fallback_path)
	return null


func _get_entity_inspect_info_safe(entity_type: String, entity_id: int) -> Dictionary:
	if world == null or entity_type.is_empty() or entity_id < 0:
		return {}
	if world.has_method("get_entity_inspect_info"):
		var raw: Variant = world.call("get_entity_inspect_info", entity_type, entity_id)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return raw as Dictionary
	# Resilient snapshot fallback so Universal Inspector & Hover Tooltip never fail!
	var snap: Dictionary = world.latest_snapshot
	if snap.is_empty():
		return {}

	if entity_type == "resource":
		var rids: PackedInt32Array = snap.get("res_ids", PackedInt32Array())
		var idx: int = rids.find(entity_id)
		if idx < 0:
			return {}
		var rkinds: PackedInt32Array = snap.get("res_kinds", PackedInt32Array())
		var ramts: PackedFloat32Array = snap.get("res_amounts", PackedFloat32Array())
		var rpos: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
		var rk: int = rkinds[idx] if idx < rkinds.size() else 0
		var amt: float = ramts[idx] if idx < ramts.size() else 0.0
		var pos: Vector3 = rpos[idx] if idx < rpos.size() else Vector3.ZERO
		var meta_map := {
			0: { "name": "Сакура", "kanji": "桜", "cat": "Лесной ресурс", "label": "Дерева", "max": 125.0, "icon": "ico_res_wood.png", "col": COL_RES_WOOD, "desc": "Цветущее дерево сакуры. Отправьте крестьян (ПКМ), чтобы рубить древесину." },
			1: { "name": "Бамбуковая роща", "kanji": "竹", "cat": "Лесной ресурс", "label": "Дерева", "max": 125.0, "icon": "ico_res_wood.png", "col": COL_RES_WOOD, "desc": "Крепкий бамбук для строительства и луков. Отправьте крестьян (ПКМ)." },
			2: { "name": "Багровый клён", "kanji": "紅葉", "cat": "Лесной ресурс", "label": "Дерева", "max": 125.0, "icon": "ico_res_wood.png", "col": COL_RES_WOOD, "desc": "Осенний японский клён. Отправьте крестьян (ПКМ), чтобы добыть древесину." },
			3: { "name": "Горная сосна", "kanji": "松", "cat": "Лесной ресурс", "label": "Дерева", "max": 125.0, "icon": "ico_res_wood.png", "col": COL_RES_WOOD, "desc": "Стройная горная сосна. Отправьте крестьян (ПКМ), чтобы рубить древесину." },
			4: { "name": "Золотая жила", "kanji": "金鉱", "cat": "Месторождение", "label": "Золота", "max": 1100.0, "icon": "ico_res_gold.png", "col": COL_RES_GOLD, "desc": "Богатая жила золота Кобан. Необходимо для самураев, эпох и технологий." },
			5: { "name": "Каменная скала", "kanji": "石切場", "cat": "Месторождение", "label": "Камня", "max": 600.0, "icon": "ico_res_stone.png", "col": COL_RES_STONE, "desc": "Камень Исигаки для замков, башен и крепостных стен." },
			6: { "name": "Ягодный куст", "kanji": "木苺", "cat": "Природная пища", "label": "Пищи", "max": 180.0, "icon": "ico_res_rice.png", "col": COL_RES_FOOD, "desc": "Дикие лесные ягоды — быстрый источник пищи на старте матча." },
		}
		var rm: Dictionary = meta_map.get(rk, meta_map[0])
		return {
			"type": "resource",
			"id": entity_id,
			"kind": rk,
			"name": rm["name"],
			"kanji": rm["kanji"],
			"category": rm["cat"],
			"desc": rm["desc"],
			"hp": 0.0,
			"max_hp": 0.0,
			"res_cur": amt,
			"res_max": maxf(amt, float(rm["max"])),
			"res_label": rm["label"],
			"icon_path": rm["icon"],
			"accent_col": rm["col"],
			"can_gather": true,
			"is_hostile": false,
			"enterprise": {},
			"team": -1,
			"pos": pos,
		}

	if entity_type == "animal":
		var aids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
		var idx: int = aids.find(entity_id)
		if idx < 0:
			return {}
		var akinds: PackedInt32Array = snap.get("animal_kinds", PackedInt32Array())
		var ahp: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
		var amhp: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())
		var apos: PackedVector3Array = snap.get("animal_positions", PackedVector3Array())
		var afood: PackedFloat32Array = snap.get("animal_food_remaining", PackedFloat32Array())
		var adead: PackedByteArray = snap.get("animal_dead", PackedByteArray())
		var ak: int = akinds[idx] if idx < akinds.size() else 7
		var hp_v: float = ahp[idx] if idx < ahp.size() else 0.0
		var mhp_v: float = maxf(1.0, amhp[idx] if idx < amhp.size() else 1.0)
		var pos: Vector3 = apos[idx] if idx < apos.size() else Vector3.ZERO
		var is_dead: bool = (adead[idx] != 0) if idx < adead.size() else false
		var ameta := {
			7:  { "name": "Дикий олень", "kanji": "鹿", "cat": "Мирный зверь", "hostile": false, "gather": true, "food": 260.0, "icon": "ico_res_rice.png", "col": Color(0.66, 0.94, 0.44), "desc": "Пугливый лесной олень. Отправьте крестьян на охоту ради богатого запаса пищи." },
			8:  { "name": "Лесная лиса", "kanji": "狐", "cat": "Дух леса", "hostile": false, "gather": false, "food": 0.0, "icon": "icons/yokai_kitsune.png", "col": COL_KITSUNE, "desc": "Священная лиса Инари. Приносит благосклонность Кицунэ тем, кто бережёт природу." },
			9:  { "name": "Волк Аматэрасу", "kanji": "白狼", "cat": "Священный дух", "hostile": false, "gather": false, "food": 0.0, "icon": "icons/yokai_kitsune.png", "col": COL_GOLD_BRIGHT, "desc": "Белоснежный волк Солнца, хранитель долины." },
			10: { "name": "Дикий Они", "kanji": "鬼", "cat": "Враждебный ёкай", "hostile": true, "gather": false, "food": 0.0, "icon": "icons/yokai_oni.png", "col": COL_ONI, "desc": "Свирепый демон-ёкай, стерегущий проклятые земли. Атакует подошедшие отряды." },
			11: { "name": "Горный Тэнгу", "kanji": "天狗", "cat": "Враждебный ёкай", "hostile": true, "gather": false, "food": 0.0, "icon": "icons/yokai_tengu.png", "col": COL_ONI, "desc": "Крылатый мастер клинка, охраняющий древние святыни." },
			12: { "name": "Яко (Ногицунэ)", "kanji": "野狐", "cat": "Проклятый Лис-Ёкай", "hostile": true, "gather": false, "food": 0.0, "icon": "icons/yokai_kitsune.png", "col": COL_ONI, "desc": "Злобный дикий лис-оборотень Ногицунэ, порождённый проклятым лисьим огнём Ониби. Свирепый страж древних руин." },
			13: { "name": "Речной Каппа", "kanji": "河童", "cat": "Враждебный ёкай", "hostile": true, "gather": false, "food": 0.0, "icon": "icons/yokai_kappa.png", "col": COL_ONI, "desc": "Хищный водяной дух. Опасен для одиночных крестьян." },
			14: { "name": "Лютый волк", "kanji": "狼", "cat": "Дикий хищник", "hostile": true, "gather": false, "food": 160.0, "icon": "icons/animal_wolf.png", "col": Color(0.95, 0.34, 0.28), "desc": "Свирепый лесной хищник! Атакует крестьян и охраняет охотничьи угодья. Уничтожьте стаю воинами." },
		}
		var am: Dictionary = ameta.get(ak, ameta[14])
		var title_s: String = str(am["name"])
		var cat_s: String = str(am["cat"])
		var desc_s: String = str(am["desc"])
		var res_cur_v: float = float(am["food"])
		var res_max_v: float = float(am["food"])
		var res_lbl_s: String = "Пищи"
		if ak == 7:
			var food_rem: float = afood[idx] if idx < afood.size() else 260.0
			res_cur_v = food_rem
			res_max_v = 260.0
			res_lbl_s = "Мясо"
			if is_dead:
				title_s = "Тушка оленя"
				cat_s = "Добыча (Мясо)"
				desc_s = "Поверженный олень. Отправьте крестьян ПКМ для быстрой разделки мяса."
				hp_v = 0.0
				mhp_v = 0.0
		return {
			"type": "animal",
			"id": entity_id,
			"kind": ak,
			"name": title_s,
			"kanji": am["kanji"],
			"category": cat_s,
			"desc": desc_s,
			"hp": hp_v,
			"max_hp": mhp_v,
			"res_cur": res_cur_v,
			"res_max": res_max_v,
			"res_label": res_lbl_s,
			"icon_path": am["icon"],
			"accent_col": am["col"],
			"can_gather": bool(am["gather"]),
			"is_hostile": bool(am["hostile"]),
			"is_dead": is_dead,
			"enterprise": {},
			"team": -1,
			"pos": pos,
		}

	if entity_type == "sacred_site":
		var sites := _collect_sacred_sites_list(snap)
		for sv in sites:
			if sv is Dictionary and int((sv as Dictionary).get("id", -1)) == entity_id:
				var sd: Dictionary = sv as Dictionary
				var ot: int = int(sd.get("owner_team", -1))
				var owner_txt := "Нейтрально"
				if ot == world.local_team:
					owner_txt = "Ваш клан"
				elif ot >= 0:
					owner_txt = "Враг"
				return {
					"type": "sacred_site",
					"id": entity_id,
					"name": str(sd.get("name", "Священные Тории")),
					"kanji": "神域",
					"category": "Святилище · %s" % owner_txt,
					"desc": "Древние врата Тории. Удержание приносит +1.5 Золота/с и +1.15 Духа/с. Контроль всех 3 святилищ 3:00 дарует победу «Божественное Вознесение».",
					"hp": 0.0,
					"max_hp": 0.0,
					"res_cur": float(sd.get("progress", 0.0)) * 100.0,
					"res_max": 100.0,
					"res_label": "% захвата",
					"icon_path": "icons/bldg_jp_shrine.png",
					"accent_col": COL_GOLD_BRIGHT,
					"can_gather": false,
					"is_hostile": false,
					"enterprise": {},
					"team": ot,
					"pos": Vector3(float(sd.get("x", 0.0)), float(sd.get("y", 0.0)), float(sd.get("z", 0.0))),
				}
		return {}

	if entity_type == "treasure":
		var trs: Variant = snap.get("treasures", [])
		if trs is Array:
			for tv in (trs as Array):
				if tv is Dictionary and int((tv as Dictionary).get("id", -1)) == entity_id:
					var td: Dictionary = tv as Dictionary
					var tkind: int = int(td.get("kind", 0))
					var claimed: bool = bool(td.get("claimed", false))
					var tname: String = str(td.get("name", "")).strip_edges()
					if tname.is_empty():
						tname = "Реликварий Сакуры" if tkind == 1 else "Сундук Кобан"
					var reward_txt: String = str(td.get("reward_text", "")).strip_edges()
					var guards: int = int(td.get("guardians_alive", 0))
					var inside_line: String = ("Внутри клада: %s" % reward_txt) if not reward_txt.is_empty() else "Внутри клада: золото, ресурсы и благословение Ками."
					var guard_line: String = ("Охрана: %d ёкаев" % guards) if guards > 0 else "Охрана повержена — подведите отряд, чтобы забрать!"
					var full_desc: String = ("Сокровище уже забрано." + ("\nПолучено: %s" % reward_txt if not reward_txt.is_empty() else "")) if claimed else ("%s\n%s" % [inside_line, guard_line])
					var cat_txt: String = "Собрано" if claimed else (("Охрана: %d ёкаев" % guards) if guards > 0 else "Охрана повержена · Свободен")
					return {
						"type": "treasure",
						"id": entity_id,
						"name": tname,
						"kanji": "秘宝",
						"category": cat_txt,
						"desc": full_desc,
						"reward_text": reward_txt,
						"guardians_alive": guards,
						"claimed": claimed,
						"hp": 0.0,
						"max_hp": 0.0,
						"res_cur": 0.0,
						"res_max": 0.0,
						"res_label": reward_txt,
						"icon_path": "icons/tech_market_koban.png",
						"accent_col": COL_RES_GOLD,
						"can_gather": false,
						"is_hostile": false,
						"enterprise": {},
						"team": -1,
						"pos": td.get("pos", Vector3.ZERO),
					}
		return {}

	if entity_type == "building":
		var brec := world.get_building_record(entity_id)
		if brec.is_empty():
			return {}
		var bkind: int = int(brec.get("kind", 0))
		var bmeta: Dictionary = world.buildings_meta[bkind] if bkind >= 0 and bkind < world.buildings_meta.size() else {}
		var ent := _get_enterprise_for_building_safe(entity_id)
		return {
			"type": "building",
			"id": entity_id,
			"kind": bkind,
			"name": str(ent.get("name", bmeta.get("name", "Постройка"))) if not ent.is_empty() else str(bmeta.get("name", "Постройка")),
			"kanji": "匠" if not ent.is_empty() else "",
			"category": "Мирное предприятие" if not ent.is_empty() else _get_building_role_badge(bmeta, brec),
			"desc": str(ent.get("desc", bmeta.get("description", ""))) if not ent.is_empty() else str(bmeta.get("description", "")),
			"hp": float(brec.get("hp", 0.0)),
			"max_hp": maxf(1.0, float(brec.get("max_hp", 1.0))),
			"res_cur": float(ent.get("resource_remaining", 0.0)) if not ent.is_empty() else 0.0,
			"res_max": float(ent.get("max_resource", 0.0)) if not ent.is_empty() else 0.0,
			"res_label": _enterprise_res_label(int(ent.get("kind", 0))) if not ent.is_empty() else "",
			"icon_path": _enterprise_icon_path(int(ent.get("kind", 0))) if not ent.is_empty() else str(bmeta.get("icon_path", "icons/bldg_jp_tc.png")),
			"accent_col": _enterprise_accent_color(int(ent.get("kind", 0))) if not ent.is_empty() else COL_GOLD_BRIGHT,
			"can_gather": (not ent.is_empty() and int(ent.get("status", 0)) == 2 and int(ent.get("allied_team", -1)) == world.local_team),
			"is_hostile": (int(brec.get("team", -1)) != world.local_team and not (int(brec.get("team", -1)) in [5, 7, 8])),
			"enterprise": ent,
			"team": int(brec.get("team", -1)),
			"pos": brec.get("pos", Vector3.ZERO),
		}

	if entity_type == "unit":
		var urec := world.get_unit_record(entity_id)
		if urec.is_empty():
			return {}
		var ukind: int = int(urec.get("kind", 0))
		var uteam: int = int(urec.get("team", -1))
		var umeta: Dictionary = world.units_meta[ukind] if ukind >= 0 and ukind < world.units_meta.size() else {}
		var is_neutral_peace := (uteam in [5, 7, 8]) or (ukind in [24, 25, 27, 29])
		return {
			"type": "unit",
			"id": entity_id,
			"kind": ukind,
			"name": str(umeta.get("name", "Воин")),
			"kanji": "",
			"category": _get_unit_role_badge(ukind, umeta, uteam),
			"desc": str(umeta.get("description", "")),
			"hp": float(urec.get("hp", 0.0)),
			"max_hp": maxf(1.0, float(urec.get("max_hp", 1.0))),
			"res_cur": 0.0,
			"res_max": 0.0,
			"res_label": "",
			"icon_path": str(umeta.get("icon_path", "icons/unit_samurai.png")),
			"accent_col": COL_GOLD_BRIGHT if uteam == world.local_team else (COL_SPIRIT if is_neutral_peace else COL_ONI),
			"can_gather": false,
			"is_hostile": (uteam != world.local_team and not is_neutral_peace),
			"enterprise": {},
			"team": uteam,
			"pos": urec.get("target_pos", Vector3.ZERO),
		}
	return {}


func _enterprise_res_label(ekind: int) -> String:
	if ekind == 0:
		return "Дерева"
	if ekind == 1:
		return "Золота"
	return "Пищи"


func _enterprise_kanji(ekind: int) -> String:
	if ekind == 0:
		return "製材所"
	if ekind == 1:
		return "金山"
	return "牧場"


func _enterprise_icon_path(ekind: int) -> String:
	if ekind == 0:
		return "icons/bldg_jp_lumber.png"
	if ekind == 1:
		return "icons/bldg_jp_mining.png"
	return "icons/bldg_jp_mill.png"


func _enterprise_accent_color(ekind: int) -> Color:
	if ekind == 0:
		return COL_RES_WOOD
	if ekind == 1:
		return COL_RES_GOLD
	return COL_RES_FOOD


func _set_reserve_bar_live(cur: float, max_v: float, unit_label: String, fill_col: Color) -> void:
	var mv: float = maxf(1.0, max_v)
	_sel_hp_wrap.visible = true
	_sel_hp_bar.max_value = mv
	_sel_hp_bar.value = clampf(cur, 0.0, mv)
	var suffix := (" " + unit_label) if not unit_label.is_empty() else ""
	_sel_hp_text.text = "%d / %d%s" % [int(round(cur)), int(round(mv)), suffix]
	if _sel_hp_fill_sb != null:
		_sel_hp_fill_sb.bg_color = fill_col


func _populate_enterprise_inspector_and_deck(
	bid: int,
	rec: Dictionary,
	ent: Dictionary,
	lp: Dictionary,
	force_rebuild_cmds: bool
) -> void:
	var eid: int = int(ent.get("id", -1))
	var ekind: int = int(ent.get("kind", 0))
	var status: int = int(ent.get("status", 0))
	var allied_team: int = int(ent.get("allied_team", -1))
	var res_rem: float = float(ent.get("resource_remaining", 0.0))
	var res_max: float = maxf(1.0, float(ent.get("max_resource", 2000.0)))
	var threats_alive: int = int(ent.get("threats_alive", 0))
	var task_k: String = str(ent.get("task_kind", "")).to_lower()
	var workers_cur: int = int(ent.get("workers_count", 0))
	var workers_max: int = maxi(1, int(ent.get("max_workers", 2)))
	var res_lbl: String = _enterprise_res_label(ekind)
	var accent: Color = _enterprise_accent_color(ekind)

	var ptex := _load_any_icon_safe(_enterprise_icon_path(ekind), "icons/bldg_jp_tc.png")
	if ptex != null:
		_sel_portrait.texture = ptex
	_sel_name_lbl.text = "%s · %s" % [str(ent.get("name", "Предприятие")), _enterprise_kanji(ekind)]

	var status_badge: String
	var status_short: String
	var status_col: Color = COL_GOLD_BRIGHT
	if status == 0:
		status_badge = "Мирное предприятие · Просит помощи"
		status_short = "Свободно"
		status_col = COL_GOLD_BRIGHT
	elif status == 1:
		if task_k == "repair":
			status_badge = "Мирное предприятие · Требуется ремонт"
			status_short = "Ремонт"
			status_col = COL_GOLD_BRIGHT
		else:
			status_badge = "Мирное предприятие · Охота на угрозу"
			status_short = "Угроз: %d" % threats_alive
			status_col = Color(0.98, 0.60, 0.30)
	elif status == 2 and allied_team == world.local_team:
		status_badge = "Союзное предприятие · Работа для 1–2 крестьян"
		status_short = "Раб. %d/%d" % [workers_cur, workers_max]
		status_col = Color(0.42, 0.94, 0.62)
	elif status == 2:
		status_badge = "Союзник другого клана"
		status_short = "Занято"
		status_col = COL_MUTED
	else:
		status_badge = "Предприятие разорено"
		status_short = "Разорено"
		status_col = COL_ONI

	_sel_role_lbl.text = status_badge
	_set_hp_bar_live(float(rec.get("hp", 0.0)), float(rec.get("max_hp", 1.0)))
	_sel_mana_wrap.visible = false

	var epills_sig := "ent_%d_%d_%d_%d_%s_%d" % [eid, status, allied_team, threats_alive, task_k, workers_cur]
	if force_rebuild_cmds or _last_pills_sig != epills_sig:
		_last_pills_sig = epills_sig
		var res_lo: String = res_lbl.to_lower()
		var ent_res_ic: String = "ic_gold.png" if res_lo.contains("золот") else ("ic_stone.png" if res_lo.contains("кам") else ("ic_wood.png" if res_lo.contains("дерев") else "ic_food.png"))
		_set_stat_pills([
			{ "icon": ent_res_ic, "v": res_lbl, "col": accent, "tip_title": "Добываемый ресурс", "tip_body": "Предприятие производит ресурс «%s» (+35%% к добыче)." % res_lbl },
			{ "icon": "ic_hp.png", "v": "%d/%d" % [workers_cur, workers_max], "col": Color(0.46, 0.94, 0.66), "tip_title": "Рабочие предприятия", "tip_body": "Назначенные крестьяне: %d из %d." % [workers_cur, workers_max] },
			{ "icon": "ic_scroll.png", "v": status_short, "col": status_col, "tip_title": "Статус предприятия", "tip_body": status_badge },
		])

	_sel_queue_box.visible = true
	_sel_queue_lbl.text = "Резерв: %d / %d %s (+35%% добыча)" % [int(round(res_rem)), int(round(res_max)), res_lbl]
	_sel_queue_bar.max_value = res_max
	_sel_queue_bar.value = clampf(res_rem, 0.0, res_max)

	_set_idle_clan_mode(false)
	_sel_multi_box.visible = false
	_sel_desc_scroll.visible = true
	var edesc: String = str(ent.get("desc", "")).strip_edges()
	if status == 2 and allied_team == world.local_team:
		edesc = "РАБОТА ДЛЯ КРЕСТЬЯН (макс. %d чел.): выделите 1–2 ваших крестьян и нажмите ПКМ по этому зданию — они встанут работать на добыче (+35%% скорости, авто-сдача в казну)." % workers_max
	elif task_k == "repair" and (status == 0 or status == 1):
		edesc = "Постройку повредила буря! Выделите крестьянина и нажмите ПКМ по зданию, чтобы починить его и открыть работу для 1–2 ваших крестьян (+35%% добычи)."
	_sel_desc_lbl.text = edesc if not edesc.is_empty() else "Мирное предприятие долины. Помогите жителям, чтобы отправить сюда до 2 крестьян на добычу (+35%)."

	var can_aff: int = 1 if _can_afford_enterprise_donation(lp, ent) else 0
	var sig := "enterprise_%d_%d_s%d_a%d_t%d_c%d" % [bid, eid, status, allied_team, threats_alive, can_aff]
	_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, ent)


func _can_afford_enterprise_donation(lp: Dictionary, ent: Dictionary) -> bool:
	if _is_training_mode():
		return true
	return (
		float(lp.get("wood", 0.0)) >= float(ent.get("req_wood", 0))
		and float(lp.get("food", 0.0)) >= float(ent.get("req_food", 0))
		and float(lp.get("stone", 0.0)) >= float(ent.get("req_stone", 0))
		and float(lp.get("gold", 0.0)) >= float(ent.get("req_gold", 0))
	)


func _format_enterprise_req_text(ent: Dictionary) -> String:
	var parts := PackedStringArray()
	var rw: int = int(ent.get("req_wood", 0))
	var rf: int = int(ent.get("req_food", 0))
	var rs: int = int(ent.get("req_stone", 0))
	var rg: int = int(ent.get("req_gold", 0))
	if rw > 0:
		parts.append("%d дерева" % rw)
	if rf > 0:
		parts.append("%d риса" % rf)
	if rs > 0:
		parts.append("%d камня" % rs)
	if rg > 0:
		parts.append("%d золота" % rg)
	return ", ".join(parts)


func _make_dossier_scroll_card(
	watermark_kanji: String,
	brief_text: String,
	metrics: Array,
	accent_col: Color
) -> PanelContainer:
	# Cohesive Edo Urushi Dark Lacquer & Burnished Gold Scroll Panel (NO jarring bright-beige rectangle, NO neon cyan pills!)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.22
	card.clip_contents = true
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override(
		"panel",
		_make_lacquer_style(Color(0.095, 0.082, 0.092, 0.96), Color(0.84, 0.69, 0.37, 0.90), 6, 1, 12, 8)
	)

	var layer := Control.new()
	layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(layer)

	# Delicate antique-gold Edo Kanji watermark tucked in the lower-right corner of dark urushi lacquer
	if not watermark_kanji.is_empty():
		var wm := Label.new()
		wm.text = watermark_kanji
		wm.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		wm.offset_left = -132.0
		wm.offset_right = -4.0
		wm.offset_top = -74.0
		wm.offset_bottom = 8.0
		wm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		wm.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kf := JapaneseUiTheme.get_kanji_font()
		if kf != null:
			wm.add_theme_font_override("font", kf)
		wm.add_theme_font_size_override("font_size", 56)
		wm.add_theme_color_override("font_color", Color(0.92, 0.78, 0.42, 0.11))
		layer.add_child(wm)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 7)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(vb)

	# Warm parchment-ivory Palatino editorial prose on dark Edo urushi lacquer
	var brief_lbl := Label.new()
	brief_lbl.text = brief_text
	brief_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brief_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	brief_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brief_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pf := JapaneseUiTheme.get_ui_font()
	if pf != null:
		brief_lbl.add_theme_font_override("font", pf)
	brief_lbl.add_theme_font_size_override("font_size", 12)
	brief_lbl.add_theme_color_override("font_color", Color(0.945, 0.910, 0.835, 1.0))
	brief_lbl.add_theme_constant_override("line_spacing", 1)
	vb.add_child(brief_lbl)

	# Traditional Dark-Lacquer Gilded Stat Seals along the bottom edge (warm gold/ivory/vermilion ink — ZERO neon cyan!)
	if not metrics.is_empty():
		var mrow := HBoxContainer.new()
		mrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mrow.add_theme_constant_override("separation", 6)
		mrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(mrow)

		for mv in metrics:
			var md: Dictionary = mv as Dictionary
			var seal := PanelContainer.new()
			seal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var raw_col: Color = md.get("col", accent_col) as Color
			# Soften any cold neon cyan into warm antique gold / celadon lacquer ink
			var val_col: Color = raw_col
			if raw_col.b > 0.78 and raw_col.g > 0.78 and raw_col.r < 0.50:
				val_col = Color(0.88, 0.84, 0.58, 1.0)
			seal.add_theme_stylebox_override(
				"panel",
				_make_lacquer_style(Color(0.062, 0.052, 0.060, 0.96), Color(0.80, 0.65, 0.36, 0.58), 4, 1, 7, 4)
			)
			var sv := VBoxContainer.new()
			sv.add_theme_constant_override("separation", 0)
			sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			seal.add_child(sv)

			var kl := Label.new()
			kl.text = str(md.get("k", ""))
			kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			kl.add_theme_font_size_override("font_size", 10)
			kl.add_theme_color_override("font_color", Color(0.78, 0.72, 0.58, 0.94))
			sv.add_child(kl)

			var vl := Label.new()
			vl.text = str(md.get("v", ""))
			vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			JapaneseUiTheme.style_ui_bold_label(vl, 12, val_col)
			sv.add_child(vl)
			mrow.add_child(seal)

	return card


func _make_ukiyo_action_card(
	title: String,
	subtitle: String,
	icon_path: String,
	stamp_text: String,
	is_hanko_primary: bool = false,
	tint: Color = Color.WHITE,
	sub_col: Color = COL_GOLD_BRIGHT,
	disabled_flag: bool = false
) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.disabled = disabled_flag
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size = Vector2(240.0, 56.0)
	if is_hanko_primary and not disabled_flag:
		JapaneseUiTheme.apply_hanko_button(btn, 10, 6, tint, true)
	else:
		JapaneseUiTheme.apply_urushi_button(btn, tint, 10, 6, false, not disabled_flag)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10.0
	hb.offset_right = -10.0
	hb.offset_top = 6.0
	hb.offset_bottom = -6.0
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	# Framed 40x40 Woodblock Portrait Medallion (warm parchment backing + gold border)
	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(40.0, 40.0)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_theme_stylebox_override(
		"panel",
		_make_lacquer_style(Color(0.955, 0.915, 0.835, 0.98), COL_GOLD_BRIGHT if not disabled_flag else COL_GOLD_SOFT, 6, 2, 2, 2)
	)
	var tex_r := TextureRect.new()
	tex_r.texture = _load_any_icon_safe(icon_path, "icons/unit_samurai.png")
	tex_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if disabled_flag:
		tex_r.modulate = Color(0.55, 0.52, 0.48, 0.72)
	icon_frame.add_child(tex_r)
	hb.add_child(icon_frame)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.add_theme_constant_override("separation", 1)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tv)

	var tl := Label.new()
	tl.text = title
	tl.clip_text = true
	tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_display_label(tl, 13, COL_HEADING if not disabled_flag else COL_MUTED, false)
	tv.add_child(tl)

	var sl := Label.new()
	sl.text = subtitle
	sl.clip_text = true
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.add_theme_font_size_override("font_size", 11)
	sl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.76) if (is_hanko_primary and not disabled_flag) else (sub_col if not disabled_flag else COL_MUTED))
	tv.add_child(sl)

	# Right-hand Japanese Hanko / Hotkey Stamp Badge
	if not stamp_text.is_empty():
		var st_box := PanelContainer.new()
		st_box.custom_minimum_size = Vector2(32.0, 26.0)
		st_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st_box.add_theme_stylebox_override(
			"panel",
			_make_lacquer_style(Color(0.055, 0.045, 0.068, 0.88), COL_GOLD_LINE, 5, 1, 6, 2)
		)
		var st_lbl := Label.new()
		st_lbl.text = stamp_text
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		JapaneseUiTheme.style_ui_bold_label(st_lbl, 11, COL_GOLD_BRIGHT if not disabled_flag else COL_MUTED)
		st_box.add_child(st_lbl)
		hb.add_child(st_box)

	return btn


func _make_deck_editorial_header(seal_kanji: String, title_text: String, status_text: String, status_col: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var seal := PanelContainer.new()
	seal.custom_minimum_size = Vector2(22.0, 20.0)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.38, 0.11, 0.09, 0.96), COL_GOLD_BRIGHT, 4, 1, 4, 0))
	var sl := Label.new()
	sl.text = seal_kanji
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kf := JapaneseUiTheme.get_kanji_font()
	if kf != null:
		sl.add_theme_font_override("font", kf)
	sl.add_theme_font_size_override("font_size", 11)
	sl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	seal.add_child(sl)
	row.add_child(seal)

	var hdr := Label.new()
	hdr.text = title_text
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.clip_text = true
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_display_label(hdr, 12, COL_GOLD_BRIGHT, false)
	row.add_child(hdr)

	if not status_text.is_empty():
		var pill := PanelContainer.new()
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override(
			"panel",
			_make_lacquer_style(Color(status_col.r * 0.22, status_col.g * 0.22, status_col.b * 0.22, 0.92), Color(status_col.r, status_col.g, status_col.b, 0.85), 5, 1, 8, 1)
		)
		var pl := Label.new()
		pl.text = status_text
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		JapaneseUiTheme.style_ui_bold_label(pl, 10, status_col)
		pill.add_child(pl)
		row.add_child(pill)

	return row


func _build_cmd_enterprise_deck(lp: Dictionary, ent: Dictionary) -> void:
	var eid: int = int(ent.get("id", -1))
	var ekind: int = int(ent.get("kind", 0))
	var status: int = int(ent.get("status", 0))
	var allied_team: int = int(ent.get("allied_team", -1))
	var task_kind: String = str(ent.get("task_kind", "")).to_lower()
	var threats_alive: int = int(ent.get("threats_alive", 0))
	var res_rem: int = int(round(float(ent.get("resource_remaining", 2000.0))))
	var threat_pos := Vector3(float(ent.get("threat_x", ent.get("x", 0.0))), 0.0, float(ent.get("threat_z", ent.get("z", 0.0))))
	var ent_pos := Vector3(float(ent.get("x", 0.0)), 0.0, float(ent.get("z", 0.0)))

	if status == 2 and allied_team != world.local_team:
		_build_cmd_enemy_notice("СОЮЗНИК ДРУГОГО КЛАНА", "Это мирное предприятие уже помогает сопернику.")
		return
	if status == 3:
		_build_cmd_enemy_notice("ПРЕДПРИЯТИЕ РАЗОРЕНО", "Мирное предприятие разрушено и больше не ведёт добычу.")
		return

	var kanji_mark := "林" if ekind == 0 else ("金" if ekind == 1 else "牧")
	var wm_kanji := "製材" if ekind == 0 else ("金山" if ekind == 1 else "牧場")
	var res_name := "Дерева" if ekind == 0 else ("Золота" if ekind == 1 else "Риса")
	var res_col := Color(0.46, 0.94, 0.66) if ekind == 0 else (COL_RES_GOLD if ekind == 1 else Color(0.76, 0.94, 0.42))

	var workers_c: int = int(ent.get("workers_count", 0))
	var workers_m: int = maxi(1, int(ent.get("max_workers", 2)))
	var status_pill := "Требуется помощь"
	var status_col := COL_GOLD_BRIGHT
	if status == 2:
		status_pill = "Союзник · Раб. %d/%d · +35%%" % [workers_c, workers_m]
		status_col = Color(0.56, 0.88, 0.64)
	elif status == 1:
		if task_kind == "repair":
			status_pill = "Требуется ремонт"
			status_col = COL_GOLD_BRIGHT
		else:
			status_pill = "Угроза активна · %d" % threats_alive
			status_col = Color(0.96, 0.56, 0.38)

	_cmd_host.add_child(_make_deck_editorial_header(
		kanji_mark,
		"Мирное предприятие · %s" % str(ent.get("name", "Мастерская")),
		status_pill,
		status_col
	))
	_cmd_host.add_child(JapaneseUiTheme.make_brush_divider(4.0, Color(0.92, 0.78, 0.42, 0.55)))

	# Balanced 2-Column Edo Scroll Dossier (Left: Urushi Lacquer Brief + 3 Gilded Seals | Right: Sculpted Action Stack)
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	_cmd_host.add_child(split)

	var is_bandits: bool = bool(ent.get("threats_are_bandits", ekind == 1))
	var brief := ""
	if status == 2:
		brief = "РАБОТА ДЛЯ КРЕСТЬЯН (до %d чел.): выделите 1–2 ваших крестьян и кликните ПКМ по предприятию — они будут добывать ресурс (+35%% скорости, авто-сдача в казну)." % workers_m
	elif task_kind == "repair":
		brief = "Постройку повредила буря! Отправьте крестьянина (ПКМ) на ремонт здания — взамен жители откроют 2 рабочих места с +35%% к добыче."
	elif task_kind == "donate":
		var req_s := _format_enterprise_req_text(ent)
		brief = "Мастерам не хватает припасов (%s) для запуска работ. Помогите ресурсами — и откроются 2 рабочих места для крестьян (+35%% добычи)." % req_s
	elif is_bandits:
		brief = "Разбойники (%d) захватили дорогу к предприятию. Выбейте бандитов поблизости, чтобы открыть 2 рабочих места для крестьян." % threats_alive
	else:
		brief = "Стая диких волков (%d) терроризирует окрестности предприятия. Перебейте хищников, чтобы открыть 2 рабочих места для крестьян." % threats_alive

	var dossier := _make_dossier_scroll_card(
		wm_kanji,
		brief,
		[
			{ "k": "Резерв", "v": "%d %s" % [res_rem, res_name], "col": res_col },
			{ "k": "Рабочие", "v": "%d / %d чел." % [workers_c, workers_m], "col": Color(0.56, 0.90, 0.66) },
			{ "k": "Бонус", "v": "+35% авто-сдача", "col": COL_KITSUNE },
		],
		res_col
	)
	split.add_child(dossier)

	var act_col := VBoxContainer.new()
	act_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_col.size_flags_stretch_ratio = 1.0
	act_col.add_theme_constant_override("separation", 8)
	split.add_child(act_col)

	if status == 0 and task_kind == "donate":
		var req_txt: String = _format_enterprise_req_text(ent)
		var can_aff: bool = _can_afford_enterprise_donation(lp, ent)
		var btn_title: String = "Передать %s" % req_txt if not req_txt.is_empty() else "Помочь предприятию"
		var help_btn := _make_ukiyo_action_card(
			btn_title,
			"Открыть предприятие (+35% добычи)" if can_aff else "Недостаточно ресурсов в казне",
			_enterprise_icon_path(ekind),
			"助",
			can_aff,
			Color(0.86, 1.0, 0.90) if can_aff else Color.WHITE,
			Color(0.62, 0.96, 0.72),
			not can_aff
		)
		help_btn.pressed.connect(func() -> void:
			_cmd_accept_quest(eid)
			_play_click()
		)
		act_col.add_child(help_btn)

		var scout_btn := _make_ukiyo_action_card(
			"Выбрать ближайшего крестьянина",
			"Подготовить работника к добыче",
			"icons/unit_villager.png",
			"[.]",
			false,
			Color.WHITE,
			COL_GOLD_BRIGHT,
			false
		)
		scout_btn.pressed.connect(func() -> void:
			_select_nearest_local_unit_to(ent_pos, true)
			_play_click()
		)
		act_col.add_child(scout_btn)

	elif (status == 0 or status == 1) and task_kind == "hunt":
		var target_noun := "разбойников" if is_bandits else "волков"
		if status == 0:
			var acc_btn := _make_ukiyo_action_card(
				"Принять задание · Защитить",
				"Очистить %s (%d) → доступ +35%%" % [target_noun, threats_alive],
				"icons/unit_samurai.png",
				"受",
				true,
				Color.WHITE,
				Color(1.0, 0.92, 0.74),
				false
			)
			acc_btn.pressed.connect(func() -> void:
				_cmd_accept_quest(eid)
				_play_click()
			)
			act_col.add_child(acc_btn)
		else:
			var army_btn := _make_ukiyo_action_card(
				"Выбрать всю армию",
				"Направить воинов против %s" % target_noun,
				"icons/unit_samurai.png",
				"[,]",
				true,
				Color.WHITE,
				Color(1.0, 0.92, 0.74),
				false
			)
			army_btn.pressed.connect(_macro_select_all_military)
			act_col.add_child(army_btn)

		var threat_btn := _make_ukiyo_action_card(
			"Найти разбойников на карте" if is_bandits else "Найти стаю волков",
			"Камера к %s · осталось: %d" % [("бандитам" if is_bandits else "волкам"), threats_alive],
			"icons/unit_ashigaru.png" if is_bandits else "icons/animal_wolf.png",
			"敵" if is_bandits else "狼",
			false,
			Color(1.06, 0.92, 0.88),
			Color(1.0, 0.76, 0.48),
			false
		)
		threat_btn.pressed.connect(func() -> void:
			if cam_input != null:
				cam_input.jump_to_world(threat_pos)
			_play_click()
		)
		act_col.add_child(threat_btn)

	elif status == 2 and allied_team == world.local_team:
		var send_btn := _make_ukiyo_action_card(
			"Отправить крестьянина (+35%)",
			"Мгновенный приказ ближайшему работнику",
			_enterprise_icon_path(ekind),
			"業",
			true,
			Color(0.76, 1.0, 0.82),
			Color(0.76, 0.98, 0.80),
			false
		)
		send_btn.pressed.connect(func() -> void:
			var vid: int = _find_nearest_local_villager_id(ent_pos, true)
			if vid >= 0:
				_cmd_gather_enterprise(PackedInt32Array([vid]), eid, false)
				push_toast("Крестьянин направлен на %s (+35%% добычи)" % str(ent.get("name", "предприятие")), Color(0.56, 0.96, 0.72), 2.8)
			else:
				push_toast("Нет доступных крестьян для отправки!", COL_GOLD_BRIGHT, 2.5)
			_play_click()
		)
		act_col.add_child(send_btn)

		var pick_btn := _make_ukiyo_action_card(
			"Выбрать ближайшего крестьянина",
			"Затем ПКМ по предприятию для работы",
			"icons/unit_villager.png",
			"[.]",
			false,
			Color.WHITE,
			COL_SPIRIT,
			false
		)
		pick_btn.pressed.connect(func() -> void:
			_select_nearest_local_unit_to(ent_pos, true)
			_play_click()
		)
		act_col.add_child(pick_btn)


func _populate_universal_object_inspector(
	etype: String,
	eid: int,
	info: Dictionary,
	lp: Dictionary,
	force_rebuild_cmds: bool
) -> void:
	# If an enterprise building was inspected via universal selection, show the full interactive Enterprise card & deck!
	var ent_v: Variant = info.get("enterprise", {})
	if ent_v is Dictionary and not (ent_v as Dictionary).is_empty():
		var brec := world.get_building_record(eid)
		_populate_enterprise_inspector_and_deck(eid, brec, ent_v as Dictionary, lp, force_rebuild_cmds)
		return

	var obj_name: String = str(info.get("name", "Объект"))
	var kanji: String = str(info.get("kanji", "")).strip_edges()
	var cat: String = str(info.get("category", "Объект карты"))
	var desc: String = str(info.get("desc", "")).strip_edges()
	var hp: float = float(info.get("hp", 0.0))
	var max_hp: float = float(info.get("max_hp", 0.0))
	var res_cur: float = float(info.get("res_cur", 0.0))
	var res_max: float = float(info.get("res_max", 0.0))
	var res_lbl: String = str(info.get("res_label", ""))
	var icon_path: String = str(info.get("icon_path", ""))
	var accent_v: Variant = info.get("accent_col", COL_GOLD_BRIGHT)
	var accent: Color = accent_v as Color if accent_v is Color else COL_GOLD_BRIGHT
	var can_gather: bool = bool(info.get("can_gather", false))
	var is_hostile: bool = bool(info.get("is_hostile", false))
	var team: int = int(info.get("team", -1))

	var fallback_icon := "icons/age_sengoku.png"
	if etype == "resource":
		fallback_icon = "ico_res_wood.png"
	elif etype == "animal":
		fallback_icon = "icons/animal_wolf.png" if is_hostile else "ico_res_rice.png"
	elif etype == "sacred_site":
		fallback_icon = "icons/bldg_jp_shrine.png"
	elif etype == "treasure":
		fallback_icon = "icons/tech_market_koban.png"

	var ptex := _load_any_icon_safe(icon_path, fallback_icon)
	if ptex != null:
		_sel_portrait.texture = ptex

	_sel_name_lbl.text = ("%s · %s" % [obj_name, kanji]) if not kanji.is_empty() else obj_name
	_sel_role_lbl.text = cat
	_set_idle_clan_mode(false)
	_sel_mana_wrap.visible = false
	_sel_multi_box.visible = false
	_sel_desc_scroll.visible = true

	if max_hp > 0.5:
		_set_hp_bar_live(hp, max_hp)
		if res_max > 0.5 and res_cur > 0.0:
			_sel_queue_box.visible = true
			_sel_queue_lbl.text = "Добыча: %d / %d %s" % [int(round(res_cur)), int(round(res_max)), res_lbl]
			_sel_queue_bar.max_value = res_max
			_sel_queue_bar.value = clampf(res_cur, 0.0, res_max)
		else:
			_sel_queue_box.visible = false
	elif res_max > 0.5:
		_set_reserve_bar_live(res_cur, res_max, res_lbl, accent)
		_sel_queue_box.visible = false
	else:
		_sel_hp_wrap.visible = false
		_sel_queue_box.visible = false

	var pills: Array = []
	if etype == "resource":
		pills.append({ "k": "Тип:", "v": res_lbl if not res_lbl.is_empty() else "Ресурс", "col": accent })
		pills.append({ "k": "Запас:", "v": "%d/%d" % [int(round(res_cur)), int(round(res_max))], "col": COL_HEADING })
		pills.append({ "k": "Добыча:", "v": "Крестьяне", "col": Color(0.62, 0.88, 0.64) })
	elif etype == "animal":
		if is_hostile:
			pills.append({ "k": "Угроза:", "v": "Опасен", "col": Color(0.96, 0.52, 0.42) })
			pills.append({ "k": "Нрав:", "v": "Агрессивный", "col": COL_ONI })
			pills.append({ "k": "Статус:", "v": "Хищник", "col": COL_GOLD_BRIGHT })
		else:
			var is_dead_a: bool = bool(info.get("is_dead", false))
			pills.append({ "k": "Нрав:", "v": "Тушка" if is_dead_a else ("Мирный" if can_gather else "Священный"), "col": accent })
			if res_max > 0.5:
				pills.append({ "k": "Запас:", "v": "%d %s" % [int(round(res_cur)), res_lbl], "col": COL_RES_FOOD })
			pills.append({ "k": "Статус:", "v": "Разделка" if is_dead_a else ("Охота" if can_gather else "Дух Ками"), "col": COL_GOLD_BRIGHT })
	elif etype == "sacred_site":
		var own_s := "Ваш клан" if team == world.local_team else ("Враг" if team >= 0 else "Нейтрально")
		pills.append({ "k": "Владелец:", "v": own_s, "col": Color(0.56, 0.88, 0.62) if team == world.local_team else (COL_ONI if team >= 0 else COL_IVORY) })
		pills.append({ "k": "Доход:", "v": "+1.5з / +1.15д", "col": COL_GOLD_BRIGHT })
	elif etype == "treasure":
		var tr_d := _find_snapshot_treasure_by_id(eid)
		var tr_reward: String = str(tr_d.get("reward_text", info.get("reward_text", ""))).strip_edges()
		var tr_guards: int = int(tr_d.get("guardians_alive", info.get("guardians_alive", 0)))
		var tr_claimed: bool = bool(tr_d.get("claimed", info.get("claimed", false)))
		pills.append({
			"icon": "ic_gold.png",
			"v": tr_reward if not tr_reward.is_empty() else "Сокровище",
			"col": COL_RES_GOLD,
			"tip_title": "Внутри клада",
			"tip_kanji": "秘宝",
			"tip_body": ("Внутри клада: %s" % tr_reward) if not tr_reward.is_empty() else "Внутри клада: золото и дары Ками.",
		})
		pills.append({
			"icon": "ic_dmg.png" if tr_guards > 0 else "ic_spirit.png",
			"v": "Забрано" if tr_claimed else (("Охрана: %d" % tr_guards) if tr_guards > 0 else "Свободен"),
			"col": COL_MUTED if tr_claimed else (Color(1.0, 0.56, 0.38) if tr_guards > 0 else Color(0.58, 0.94, 0.62)),
			"tip_title": "Охрана клада",
			"tip_kanji": "鬼" if tr_guards > 0 else "宝",
			"tip_body": "Сокровище уже забрано." if tr_claimed else (("Охрана: %d ёкаев — победите стражей, чтобы забрать клад!" % tr_guards) if tr_guards > 0 else "Охрана повержена — подведите отряд, чтобы забрать!"),
		})
	else:
		pills.append({ "k": "Тип:", "v": cat, "col": accent })

	var tr_sig_extra: String = ""
	if etype == "treasure":
		var tr_d_sig := _find_snapshot_treasure_by_id(eid)
		tr_sig_extra = "_g%d_c%d" % [int(tr_d_sig.get("guardians_alive", 0)), 1 if bool(tr_d_sig.get("claimed", false)) else 0]
	var ipills_sig := "insp_%s_%d_%d_%d_%d%s" % [etype, eid, int(round(res_cur)), int(round(hp)), team, tr_sig_extra]
	if force_rebuild_cmds or _last_pills_sig != ipills_sig:
		_last_pills_sig = ipills_sig
		_set_stat_pills(pills)

	_sel_desc_lbl.text = desc if not desc.is_empty() else "Объект долины Ками но Куни."
	var sig := "inspect_%s_%d_%d_%d%s" % [etype, eid, 1 if can_gather else 0, 1 if is_hostile else 0, tr_sig_extra]
	_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, info)


func _build_cmd_inspect_deck(info: Dictionary) -> void:
	var etype: String = str(info.get("type", ""))
	var can_gather: bool = bool(info.get("can_gather", false))
	var is_hostile: bool = bool(info.get("is_hostile", false))
	var obj_pos: Vector3 = info.get("pos", Vector3.ZERO) as Vector3
	var obj_name: String = str(info.get("name", "Объект"))
	var kanji: String = str(info.get("kanji", "物")).strip_edges()
	var res_cur: int = int(round(float(info.get("res_cur", 0.0))))
	var res_max: int = int(round(float(info.get("res_max", 0.0))))
	var res_lbl: String = str(info.get("res_label", ""))
	var hp_v: int = int(round(float(info.get("hp", 0.0))))
	var mhp_v: int = int(round(float(info.get("max_hp", 0.0))))
	var accent_v: Variant = info.get("accent_col", COL_GOLD_BRIGHT)
	var accent: Color = accent_v as Color if accent_v is Color else COL_GOLD_BRIGHT

	var status_txt := "Осмотр карты"
	var status_col := COL_GOLD_BRIGHT
	if is_hostile:
		status_txt = "Опасный противник"
		status_col = Color(0.96, 0.48, 0.40)
	elif can_gather:
		status_txt = "Доступно к добыче"
		status_col = Color(0.58, 0.88, 0.64)
	elif etype == "sacred_site":
		status_txt = "Святилище победы"
		status_col = COL_GOLD_BRIGHT
	elif etype == "treasure":
		var tr_hdr_d := _find_snapshot_treasure_by_id(int(info.get("id", -1)))
		var tr_hdr_g: int = int(tr_hdr_d.get("guardians_alive", info.get("guardians_alive", 0)))
		var tr_hdr_c: bool = bool(tr_hdr_d.get("claimed", info.get("claimed", false)))
		if tr_hdr_c:
			status_txt = "Клад собран"
			status_col = COL_MUTED
		elif tr_hdr_g > 0:
			status_txt = "Охрана: %d ёкаев" % tr_hdr_g
			status_col = Color(1.0, 0.56, 0.38)
		else:
			status_txt = "Охрана повержена!"
			status_col = Color(0.58, 0.94, 0.62)

	_cmd_host.add_child(_make_deck_editorial_header(
		kanji if not kanji.is_empty() else "物",
		"Осмотр · %s" % obj_name,
		status_txt,
		status_col
	))
	_cmd_host.add_child(JapaneseUiTheme.make_brush_divider(4.0, Color(0.92, 0.78, 0.42, 0.55)))

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	_cmd_host.add_child(split)

	var brief := ""
	var metrics: Array = []
	if is_hostile:
		brief = "Агрессивный обитатель долины — нападает на незащищённых крестьян. Выведите боевой отряд или героя клана для зачистки."
		metrics = [
			{ "k": "Здоровье", "v": "%d / %d" % [hp_v, maxi(1, mhp_v)], "col": Color(0.96, 0.52, 0.42) },
			{ "k": "Нрав", "v": "Хищник", "col": COL_ONI },
			{ "k": "Тактика", "v": "Бойцы ПКМ", "col": COL_GOLD_BRIGHT },
		]
	elif can_gather:
		brief = "Выделите крестьян и нажмите ПКМ по объекту — работники автоматически начнут добычу и доставку в ближайший склад."
		metrics = [
			{ "k": "Запас", "v": "%d / %d" % [res_cur, maxi(1, res_max)], "col": accent },
			{ "k": "Ресурс", "v": res_lbl if not res_lbl.is_empty() else "Сырьё", "col": COL_GOLD_BRIGHT },
			{ "k": "Сбор", "v": "Крестьяне", "col": Color(0.62, 0.88, 0.64) },
		]
	elif etype == "sacred_site":
		brief = "Удержите все 3 Священных Тории долины в течение 3 минут, чтобы одержать победу «Божественное Вознесение»."
		metrics = [
			{ "k": "Золото", "v": "+1.5 / сек", "col": COL_RES_GOLD },
			{ "k": "Дух Ками", "v": "+1.15 / сек", "col": COL_GOLD_BRIGHT },
			{ "k": "Захват", "v": "Воинами", "col": COL_IVORY },
		]
	elif etype == "treasure":
		var tr_b_d := _find_snapshot_treasure_by_id(int(info.get("id", -1)))
		var tr_b_rew: String = str(tr_b_d.get("reward_text", info.get("reward_text", ""))).strip_edges()
		var tr_b_g: int = int(tr_b_d.get("guardians_alive", info.get("guardians_alive", 0)))
		var tr_b_c: bool = bool(tr_b_d.get("claimed", info.get("claimed", false)))
		var inside_str: String = ("Внутри клада: %s" % tr_b_rew) if not tr_b_rew.is_empty() else "Внутри клада: древние сокровища и дары Ками."
		var guard_str: String = "Клад уже забран." if tr_b_c else (("Охрана: %d ёкаев — победите стражей, чтобы забрать сокровища!" % tr_b_g) if tr_b_g > 0 else "Охрана повержена — подведите отряд, чтобы забрать!")
		brief = "%s\n%s" % [inside_str, guard_str]
		metrics = [
			{ "k": "Внутри клада", "v": tr_b_rew if not tr_b_rew.is_empty() else "Дары Ками", "col": COL_RES_GOLD },
			{ "k": "Охрана", "v": "Забрано" if tr_b_c else (("%d ёкаев" % tr_b_g) if tr_b_g > 0 else "Повержена"), "col": COL_MUTED if tr_b_c else (Color(1.0, 0.56, 0.38) if tr_b_g > 0 else Color(0.58, 0.94, 0.62)) },
			{ "k": "Действие", "v": "Собрано" if tr_b_c else ("Убить стражей" if tr_b_g > 0 else "Подойти отрядом"), "col": COL_GOLD_BRIGHT },
		]
	else:
		brief = str(info.get("desc", "ЛКМ — осмотр любого объекта долины · ПКМ выделенным отрядом — контекстный приказ."))
		metrics = [
			{ "k": "Категория", "v": str(info.get("category", "Объект")), "col": accent },
			{ "k": "Управление", "v": "ПКМ приказ", "col": COL_GOLD_BRIGHT },
		]

	split.add_child(_make_dossier_scroll_card(kanji if not kanji.is_empty() else "物", brief, metrics, accent))

	var act_col := VBoxContainer.new()
	act_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_col.size_flags_stretch_ratio = 1.0
	act_col.add_theme_constant_override("separation", 8)
	split.add_child(act_col)

	if is_hostile:
		var ab := _make_ukiyo_action_card(
			"Выбрать всю армию",
			"Затем ПКМ по цели для атаки",
			"icons/unit_samurai.png",
			"[,]",
			true,
			Color.WHITE,
			Color(1.0, 0.90, 0.76),
			false
		)
		ab.pressed.connect(_macro_select_all_military)
		act_col.add_child(ab)

		var hb := _make_ukiyo_action_card(
			"К Герою клана",
			"Выбрать легендарного героя для охоты",
			"icons/unit_hero_shiro.png",
			"[F4]",
			false,
			Color.WHITE,
			COL_GOLD_BRIGHT,
			false
		)
		hb.pressed.connect(_macro_jump_to_hero)
		act_col.add_child(hb)

	elif can_gather:
		var vb := _make_ukiyo_action_card(
			"Выбрать ближайшего крестьянина",
			"Затем ПКМ по ресурсу для добычи",
			"icons/unit_villager.png",
			"業",
			true,
			Color(0.82, 1.0, 0.88),
			Color(0.76, 0.98, 0.82),
			false
		)
		vb.pressed.connect(func() -> void:
			_select_nearest_local_unit_to(obj_pos, true)
			_play_click()
		)
		act_col.add_child(vb)

		var idle_b := _make_ukiyo_action_card(
			"Свободный крестьянин",
			"Перейти к незанятому работнику клана",
			"icons/bldg_jp_lumber.png",
			"[.]",
			false,
			Color.WHITE,
			COL_GOLD_BRIGHT,
			false
		)
		idle_b.pressed.connect(_macro_select_idle_villager)
		act_col.add_child(idle_b)

	elif etype == "sacred_site":
		var ab := _make_ukiyo_action_card(
			"Выбрать армию для захвата",
			"Подведите воинов к Тории (+1.5з / +1.15д)",
			"icons/unit_samurai.png",
			"[,]",
			true,
			Color.WHITE,
			Color(1.0, 0.92, 0.74),
			false
		)
		ab.pressed.connect(_macro_select_all_military)
		act_col.add_child(ab)

		var nb := _make_ukiyo_action_card(
			"Следующие Священные Тории",
			"Осмотреть все 3 святилища победы",
			"icons/bldg_jp_shrine.png",
			"鳥",
			false,
			Color.WHITE,
			COL_GOLD_BRIGHT,
			false
		)
		nb.pressed.connect(_on_torii_pill_pressed)
		act_col.add_child(nb)

	elif etype == "treasure":
		var ub := _make_ukiyo_action_card(
			"Выбрать ближайший отряд",
			"Подведите воина или героя к сундуку",
			"icons/tech_market_koban.png",
			"宝",
			true,
			Color.WHITE,
			Color(1.0, 0.92, 0.72),
			false
		)
		ub.pressed.connect(func() -> void:
			_select_nearest_local_unit_to(obj_pos, false)
			_play_click()
		)
		act_col.add_child(ub)
	else:
		var hb := _make_ukiyo_action_card(
			"К Главной усадьбе",
			"Вернуться к центру вашего клана",
			"icons/bldg_jp_tc.png",
			"[H]",
			false,
			Color.WHITE,
			COL_IVORY,
			false
		)
		hb.pressed.connect(_macro_jump_to_town_center)
		act_col.add_child(hb)


func _build_cmd_neutral_npc_notice() -> void:
	# Detect Edoia Pacifist Tribe (team == 5) so clicking ANY Edoia villager or shrine shows their full Sunmo Lore!
	var is_edoia := false
	if world != null:
		if world.selected_unit_ids.size() > 0:
			var urec := world.get_unit_record(world.selected_unit_ids[0])
			if int(urec.get("team", -1)) == 5:
				is_edoia = true
		elif world.selected_building_id >= 0:
			var brec := world.get_building_record(world.selected_building_id)
			if int(brec.get("team", -1)) == 5:
				is_edoia = true

	if is_edoia:
		_cmd_host.add_child(_make_deck_editorial_header(
			"盾",
			"Племя Эдуя · Пацифисты Богини Суньмо",
			"Щит Суньмо · Неуязвимы",
			Color(0.28, 0.94, 0.88)
		))
		_cmd_host.add_child(JapaneseUiTheme.make_brush_divider(4.0, Color(0.28, 0.94, 0.88, 0.55)))

		var esplit := HBoxContainer.new()
		esplit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		esplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
		esplit.add_theme_constant_override("separation", 12)
		_cmd_host.add_child(esplit)

		esplit.add_child(_make_dossier_scroll_card(
			"孫母",
			"Богиня Суньмо даровала мирному племени Эдуя священный щит, который защищает их от любых нападений. Сами жители — убеждённые пацифисты и не берут в руки оружие, но кочевники Шумоны постоянно нападают на их земли. Разгромите стойбище Шумонов, чтобы получить Дар Суньмо!",
			[
				{ "k": "Защита", "v": "Щит Суньмо", "col": Color(0.28, 0.94, 0.88) },
				{ "k": "Вера", "v": "Пацифисты", "col": Color(0.72, 0.96, 0.78) },
				{ "k": "Враг", "v": "Набеги Шумонов", "col": Color(1.0, 0.56, 0.34) },
			],
			Color(0.28, 0.94, 0.88)
		))

		var e_act := VBoxContainer.new()
		e_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e_act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		e_act.size_flags_stretch_ratio = 1.0
		e_act.add_theme_constant_override("separation", 8)
		esplit.add_child(e_act)

		var es_b := _make_ukiyo_action_card(
			"Выбрать армию",
			"Разгромите кочевников Шумонов ради Дара Суньмо",
			"icons/unit_samurai.png",
			"[,]",
			true,
			Color.WHITE,
			Color(0.72, 0.98, 0.95),
			false
		)
		es_b.pressed.connect(_macro_select_all_military)
		e_act.add_child(es_b)
		return

	_cmd_host.add_child(_make_deck_editorial_header(
		"民",
		"Мирный житель долины",
		"Диалог и задания",
		COL_GOLD_BRIGHT
	))
	_cmd_host.add_child(JapaneseUiTheme.make_brush_divider(4.0, Color(0.92, 0.78, 0.42, 0.55)))

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	_cmd_host.add_child(split)

	split.add_child(_make_dossier_scroll_card(
		"縁",
		"Подведите любого своего воина, героя или разведчика поближе — житель расскажет новости долины или попросит о помощи.",
		[
			{ "k": "Отношение", "v": "Мирный", "col": Color(0.58, 0.88, 0.64) },
			{ "k": "Действие", "v": "Подойти", "col": COL_IVORY },
			{ "k": "Путь Света", "v": "+Кицунэ", "col": COL_KITSUNE },
		],
		COL_GOLD_BRIGHT
	))

	var act_col := VBoxContainer.new()
	act_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_col.size_flags_stretch_ratio = 1.0
	act_col.add_theme_constant_override("separation", 8)
	split.add_child(act_col)

	var scout_b := _make_ukiyo_action_card(
		"Выбрать армию / разведчика",
		"Отправьте отряд к жителю для разговора",
		"icons/unit_samurai.png",
		"[,]",
		true,
		Color.WHITE,
		Color(1.0, 0.92, 0.74),
		false
	)
	scout_b.pressed.connect(_macro_select_all_military)
	act_col.add_child(scout_b)

	var tc_b := _make_ukiyo_action_card(
		"К Главной усадьбе",
		"Вернуться к центру вашего клана",
		"icons/bldg_jp_tc.png",
		"[H]",
		false,
		Color.WHITE,
		COL_GOLD_BRIGHT,
		false
	)
	tc_b.pressed.connect(_macro_jump_to_town_center)
	act_col.add_child(tc_b)


func _find_nearest_local_villager_id(target_pos: Vector3, prefer_idle: bool = true) -> int:
	if world == null:
		return -1
	var snap: Dictionary = world.latest_snapshot
	var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	var orders: PackedInt32Array = snap.get("unit_orders", PackedInt32Array())
	var pos_arr: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var has_orders: bool = (orders.size() == ids.size())

	var best_idle_id: int = -1
	var best_idle_d2: float = 1e12
	var best_any_id: int = -1
	var best_any_d2: float = 1e12
	for i in range(ids.size()):
		if teams[i] != world.local_team or kinds[i] != 0 or hps[i] <= 0.0:
			continue
		if (flags[i] & 1) != 0:
			continue
		var p: Vector3 = pos_arr[i] if i < pos_arr.size() else Vector3.ZERO
		var d2: float = Vector2(p.x - target_pos.x, p.z - target_pos.z).length_squared()
		if d2 < best_any_d2:
			best_any_d2 = d2
			best_any_id = ids[i]
		if prefer_idle and (not has_orders or orders[i] == 0) and d2 < best_idle_d2:
			best_idle_d2 = d2
			best_idle_id = ids[i]
	return best_idle_id if best_idle_id >= 0 else best_any_id


func _select_nearest_local_unit_to(target_pos: Vector3, villagers_only: bool = false) -> void:
	if world == null or cam_input == null:
		return
	var pick_id: int = -1
	if villagers_only:
		pick_id = _find_nearest_local_villager_id(target_pos, true)
	else:
		var snap: Dictionary = world.latest_snapshot
		var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
		var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
		var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
		var flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
		var pos_arr: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
		var best_d2: float = 1e12
		for i in range(ids.size()):
			if teams[i] != world.local_team or hps[i] <= 0.0 or (flags[i] & 1) != 0:
				continue
			var p: Vector3 = pos_arr[i] if i < pos_arr.size() else Vector3.ZERO
			var d2: float = Vector2(p.x - target_pos.x, p.z - target_pos.z).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				pick_id = ids[i]
	if pick_id < 0:
		push_toast("Нет доступных отрядов вашего клана!", COL_GOLD_BRIGHT, 2.5)
		return
	world.set_selection(PackedInt32Array([pick_id]), -1)
	var rec := world.get_unit_record(pick_id)
	if not rec.is_empty():
		cam_input.jump_to_world(rec.get("target_pos", world.get_local_base_position()) as Vector3)


# --- Sleek Contextual Hover Tooltip & Tactical Cursor Feedback ---

func _on_hover_entity_changed(entity_type: String, entity_id: int, screen_pos: Vector2) -> void:
	_hover_screen_pos = screen_pos
	_hover_has_pos = true
	if entity_type.is_empty() or entity_id < 0:
		if _hover_tooltip != null:
			_hover_tooltip.visible = false
		_hover_last_sig = ""
		return
	_update_hover_tooltip_live()


func _update_hover_tooltip_live() -> void:
	if _hover_tooltip == null or world == null:
		return
	if not _hud_visible or (_karma_modal != null and _karma_modal.visible) or (_settings_modal != null and _settings_modal.visible) or (_victory_overlay != null and _victory_overlay.visible) or (_clan_scroll_popup != null and _clan_scroll_popup.visible) or (_smart_tooltip_panel != null and _smart_tooltip_panel.visible):
		_hover_tooltip.visible = false
		return
	var vp := get_viewport()
	if vp == null:
		return
	# Hide world tooltip immediately when hovering any interactive HUD control
	var hov_ctrl := vp.gui_get_hovered_control()
	if hov_ctrl != null and hov_ctrl != _root:
		_hover_tooltip.visible = false
		return

	var etype: String = str(world.get("hovered_entity_type"))
	var eid: int = int(world.get("hovered_entity_id"))
	if etype.is_empty() or eid < 0:
		_hover_tooltip.visible = false
		_hover_last_sig = ""
		return

	var tip := _compute_hover_tooltip_data(etype, eid)
	if tip.is_empty():
		_hover_tooltip.visible = false
		_hover_last_sig = ""
		return

	var title_txt: String = str(tip["title"])
	var sub_txt: String = str(tip.get("sub", ""))
	var act_txt: String = str(tip["action"])
	var act_col: Color = tip["action_col"] as Color
	var dot_col: Color = tip["dot_col"] as Color
	var border_col: Color = tip["border_col"] as Color

	var sig := "%s|%s|%s|%s" % [title_txt, sub_txt, act_txt, dot_col.to_html(false)]
	if sig != _hover_last_sig or not _hover_tooltip.visible:
		_hover_last_sig = sig
		_hover_title_lbl.text = title_txt
		if _hover_sub_lbl != null:
			_hover_sub_lbl.text = sub_txt
			_hover_sub_lbl.visible = not sub_txt.is_empty()
		_hover_action_lbl.text = act_txt
		_hover_action_lbl.visible = not act_txt.is_empty()
		_hover_action_lbl.add_theme_color_override("font_color", act_col)
		if _hover_dot_sb != null:
			_hover_dot_sb.bg_color = dot_col
		if _hover_panel_sb != null:
			_hover_panel_sb.border_color = border_col
		_hover_tooltip.visible = true
		_hover_tooltip.reset_size()

	var mpos: Vector2 = _hover_screen_pos if _hover_has_pos else vp.get_mouse_position()
	var live_mp: Vector2 = vp.get_mouse_position()
	var vp_sz: Vector2 = vp.get_visible_rect().size
	if live_mp.x > 4.0 and live_mp.y > 52.0 and live_mp.x < vp_sz.x - 4.0 and live_mp.y < vp_sz.y - 4.0:
		if not _hover_has_pos or live_mp.distance_squared_to(_hover_screen_pos) < 160.0 * 160.0:
			mpos = live_mp
	var tip_sz: Vector2 = _hover_tooltip.get_combined_minimum_size()
	var px: float = mpos.x + 18.0
	var py: float = mpos.y + 14.0
	if px + tip_sz.x > vp_sz.x - 10.0:
		px = mpos.x - tip_sz.x - 14.0
	if py + tip_sz.y > vp_sz.y - 10.0:
		py = mpos.y - tip_sz.y - 12.0
	_hover_tooltip.position = Vector2(
		clampf(px, 10.0, maxf(10.0, vp_sz.x - tip_sz.x - 10.0)),
		clampf(py, 56.0, maxf(56.0, vp_sz.y - tip_sz.y - 10.0))
	)


func _compute_hover_tooltip_data(etype: String, eid: int) -> Dictionary:
	var info := _get_entity_inspect_info_safe(etype, eid)
	if info.is_empty():
		return {}

	var obj_name: String = str(info.get("name", "Объект"))
	var hp: float = float(info.get("hp", 0.0))
	var max_hp: float = float(info.get("max_hp", 0.0))
	var res_cur: float = float(info.get("res_cur", 0.0))
	var res_lbl: String = str(info.get("res_label", "")).to_lower()
	var is_hostile: bool = bool(info.get("is_hostile", false))
	var team: int = int(info.get("team", -1))
	var ent_var: Variant = info.get("enterprise", {})
	var ent: Dictionary = ent_var as Dictionary if ent_var is Dictionary else {}
	if ent.is_empty() and etype == "building":
		ent = _get_enterprise_for_building_safe(eid)

	# Inspect current local unit selection to produce exact contextual RMB hints!
	var has_local_vill: bool = false
	var has_local_mil: bool = false
	var has_any_local: bool = false
	for suid in world.selected_unit_ids:
		var urec := world.get_unit_record(suid)
		if urec.is_empty() or int(urec.get("team", -1)) != world.local_team:
			continue
		has_any_local = true
		if int(urec.get("kind", -1)) == 0:
			has_local_vill = true
		else:
			has_local_mil = true

	var title_txt: String = obj_name
	var sub_txt: String = ""
	var dot_col: Color = COL_GOLD_BRIGHT
	var border_col: Color = COL_GOLD_LINE
	var action_txt: String = "ЛКМ — Подробная информация"
	var action_col: Color = Color(0.84, 0.80, 0.72)

	if not ent.is_empty():
		var est: int = int(ent.get("status", 0))
		var eallied: int = int(ent.get("allied_team", -1))
		var ekind: int = int(ent.get("kind", 0))
		if est == 2 and eallied == world.local_team:
			title_txt = "%s · Союзник (+35%%)" % obj_name
			dot_col = Color(0.42, 0.94, 0.78)
			border_col = Color(0.42, 0.92, 0.82, 0.92)
			if has_local_vill:
				action_txt = "ПКМ — Собирать пищу (+35%)" if ekind == 2 else "ПКМ — Работать на предприятии (+35%)"
				action_col = Color(0.66, 0.95, 0.44) if ekind == 2 else Color(0.46, 0.94, 0.92)
			else:
				action_txt = "ЛКМ — Управление · ПКМ крестьянином (+35%)"
				action_col = Color(0.46, 0.94, 0.92)
		elif est == 0:
			title_txt = "%s · Просит помощи" % obj_name
			dot_col = COL_GOLD_BRIGHT
			border_col = COL_GOLD_BRIGHT
			if has_any_local:
				action_txt = "ЛКМ — Осмотреть · ПКМ — Подойти и помочь"
				action_col = Color(0.46, 0.90, 1.0)
			else:
				action_txt = "ЛКМ — Открыть задание предприятия"
				action_col = COL_GOLD_BRIGHT
		elif est == 1:
			var th: int = int(ent.get("threats_alive", 0))
			title_txt = "%s · Угроз: %d" % [obj_name, th]
			dot_col = Color(0.98, 0.62, 0.30)
			action_txt = "ЛКМ — Показать расположение угрозы"
			action_col = Color(0.98, 0.76, 0.44)
		else:
			title_txt = "%s · %s" % [obj_name, "Союзник врага" if est == 2 else "Разорено"]
			dot_col = COL_MUTED

	elif etype == "resource":
		var rk: int = int(info.get("kind", -1))
		if res_cur > 0.0:
			title_txt = "%s · %d %s" % [obj_name, int(round(res_cur)), res_lbl]
		var name_lo: String = obj_name.to_lower()
		var is_wood: bool = (rk >= 0 and rk <= 3) or res_lbl.contains("дерев") or name_lo.contains("сакур") or name_lo.contains("бамбук") or name_lo.contains("клён") or name_lo.contains("сосн")
		var is_stone: bool = (rk == 5) or res_lbl.contains("кам") or name_lo.contains("кам")
		var is_gold: bool = (rk == 4) or res_lbl.contains("золот") or name_lo.contains("золот")
		var is_berry: bool = (rk == 6) or res_lbl.contains("пищ") or res_lbl.contains("ед") or res_lbl.contains("ягод") or res_lbl.contains("рис") or name_lo.contains("ягод")
		if is_wood:
			dot_col = Color(0.42, 0.92, 0.56)
			if has_local_vill:
				action_txt = "ПКМ — Рубить дерево"
				action_col = Color(0.42, 0.92, 0.56)
		elif is_gold or is_stone:
			dot_col = COL_RES_STONE if is_stone else COL_RES_GOLD
			if has_local_vill:
				action_txt = "ПКМ — Добывать руду"
				action_col = Color(1.0, 0.86, 0.36)
		elif is_berry:
			dot_col = Color(0.66, 0.95, 0.44)
			if has_local_vill:
				action_txt = "ПКМ — Собирать пищу"
				action_col = Color(0.66, 0.95, 0.44)

	elif etype == "animal":
		var is_dead_hov: bool = bool(info.get("is_dead", false))
		if max_hp > 0.5:
			title_txt = "%s · %d/%d HP" % [obj_name, int(ceil(hp)), int(round(max_hp))]
		elif res_cur > 0.0:
			title_txt = "%s · %d %s" % [obj_name, int(round(res_cur)), res_lbl]
		if is_hostile:
			dot_col = Color(1.0, 0.36, 0.30)
			border_col = Color(0.94, 0.30, 0.26, 0.92)
			if has_local_mil or has_any_local:
				action_txt = "ПКМ — Атаковать"
				action_col = Color(1.0, 0.44, 0.38)
		elif bool(info.get("can_gather", false)):
			dot_col = Color(0.66, 0.95, 0.44)
			if has_local_vill:
				action_txt = "ПКМ — Разделывать мясо" if is_dead_hov else "ПКМ — Охотиться (пища)"
				action_col = Color(0.66, 0.95, 0.44)
		else:
			dot_col = COL_KITSUNE

	elif etype == "sacred_site":
		var st_lbl := "Под контролем" if team == world.local_team else ("Враг" if team >= 0 else "Нейтрально")
		title_txt = "%s · %s" % [obj_name, st_lbl]
		dot_col = COL_GOLD_BRIGHT if team == world.local_team else (COL_ONI if team >= 0 else COL_SPIRIT)
		if has_any_local:
			action_txt = "ПКМ — Отправить отряд к святилищу"
			action_col = COL_GOLD_BRIGHT

	elif etype == "treasure":
		var tr_hov := _find_snapshot_treasure_by_id(eid)
		var tr_name: String = str(tr_hov.get("name", obj_name)).strip_edges()
		if not tr_name.is_empty():
			title_txt = tr_name
		var tr_reward: String = str(tr_hov.get("reward_text", info.get("reward_text", ""))).strip_edges()
		var tr_guards: int = int(tr_hov.get("guardians_alive", info.get("guardians_alive", 0)))
		var tr_claimed: bool = bool(tr_hov.get("claimed", info.get("claimed", false)))
		dot_col = COL_RES_GOLD if not tr_claimed else COL_MUTED
		border_col = Color(0.98, 0.80, 0.30, 0.94) if not tr_claimed else COL_GOLD_SOFT
		if tr_claimed:
			title_txt = "%s · Забрано" % title_txt
			sub_txt = ("Получено: %s" % tr_reward) if not tr_reward.is_empty() else ""
			action_txt = "Сокровище уже забрано"
			action_col = COL_MUTED
		else:
			sub_txt = ("Внутри клада: %s" % tr_reward) if not tr_reward.is_empty() else "Внутри клада: золото и дары Ками"
			if tr_guards > 0:
				action_txt = "Охрана: %d ёкаев" % tr_guards
				action_col = Color(1.0, 0.56, 0.38)
			else:
				action_txt = "Охрана повержена — подведите отряд, чтобы забрать!"
				action_col = Color(0.64, 0.96, 0.52)

	elif etype == "building":
		if max_hp > 0.5:
			title_txt = "%s · %d/%d HP" % [obj_name, int(ceil(hp)), int(round(max_hp))]
		var brec := world.get_building_record(eid)
		var bkind: int = int(brec.get("kind", -1))
		var constructed: bool = (int(brec.get("flags", 1)) & 1) != 0
		if team == world.local_team:
			dot_col = Color(0.42, 0.92, 0.56)
			if has_local_vill and (not constructed or hp < max_hp * 0.99):
				action_txt = "ПКМ — Строить / Чинить"
				action_col = Color(0.42, 0.92, 0.56)
			elif has_local_vill and bkind == 5:
				action_txt = "ПКМ — Собирать пищу"
				action_col = Color(0.66, 0.95, 0.44)
		elif team in [5, 7, 8]:
			dot_col = COL_SPIRIT
			if has_any_local:
				action_txt = "ЛКМ — Осмотреть · ПКМ — Подойти и помочь"
				action_col = Color(0.46, 0.90, 1.0)
		else:
			dot_col = Color(1.0, 0.36, 0.30)
			border_col = Color(0.94, 0.30, 0.26, 0.92)
			if has_local_mil or has_any_local:
				action_txt = "ПКМ — Атаковать"
				action_col = Color(1.0, 0.44, 0.38)

	elif etype == "unit":
		if max_hp > 0.5:
			title_txt = "%s · %d/%d HP" % [obj_name, int(ceil(hp)), int(round(max_hp))]
		var urec := world.get_unit_record(eid)
		var ukind: int = int(urec.get("kind", -1))
		var is_quest_npc: bool = (team in [5, 7, 8]) or (ukind in [24, 25, 27, 29])
		if team == world.local_team:
			dot_col = Color(0.42, 0.92, 0.56)
		elif is_quest_npc:
			dot_col = COL_SPIRIT
			border_col = Color(0.46, 0.90, 1.0, 0.92)
			if has_any_local:
				action_txt = "ЛКМ — Осмотреть · ПКМ — Подойти и помочь"
				action_col = Color(0.46, 0.90, 1.0)
		else:
			dot_col = Color(1.0, 0.36, 0.30)
			border_col = Color(0.94, 0.30, 0.26, 0.92)
			if has_local_mil or has_any_local:
				action_txt = "ПКМ — Атаковать"
				action_col = Color(1.0, 0.44, 0.38)

	return {
		"title": title_txt,
		"sub": sub_txt,
		"action": action_txt,
		"action_col": action_col,
		"dot_col": dot_col,
		"border_col": border_col,
	}


class _ToriiIconControl extends Control:
	var accent_col: Color = Color(0.92, 0.26, 0.18, 1.0)

	func set_accent(col: Color) -> void:
		if accent_col != col:
			accent_col = col
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 6.0 or h < 6.0:
			return
		var rim := Color(1.0, 0.90, 0.52, 0.96)
		# Curved top kasagi beam (vermilion + gold trim)
		draw_line(Vector2(w * 0.08, h * 0.24), Vector2(w * 0.50, h * 0.19), accent_col, 2.8, true)
		draw_line(Vector2(w * 0.50, h * 0.19), Vector2(w * 0.92, h * 0.24), accent_col, 2.8, true)
		draw_line(Vector2(w * 0.12, h * 0.16), Vector2(w * 0.88, h * 0.16), rim, 1.2, true)
		# Lower nuki tie beam
		draw_line(Vector2(w * 0.18, h * 0.42), Vector2(w * 0.82, h * 0.42), accent_col, 2.2, true)
		# Two vertical hashira pillars
		draw_line(Vector2(w * 0.30, h * 0.24), Vector2(w * 0.27, h * 0.88), accent_col, 2.4, true)
		draw_line(Vector2(w * 0.70, h * 0.24), Vector2(w * 0.73, h * 0.88), accent_col, 2.4, true)
		# Center gakuzuka plaque
		draw_rect(Rect2(Vector2(w * 0.44, h * 0.24), Vector2(w * 0.12, h * 0.18)), rim, true)


class _BrushCooldownSweep extends Control:
	var _ratio: float = 0.0

	func set_ratio(r: float) -> void:
		var clamped := clampf(r, 0.0, 1.0)
		if absf(clamped - _ratio) > 0.008:
			_ratio = clamped
			queue_redraw()

	func _draw() -> void:
		if _ratio <= 0.005:
			return
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.5
		if rad < 4.0:
			return
		var segs := maxi(4, int(ceil(_ratio * 24.0)))
		var pts := PackedVector2Array()
		pts.append(c)
		var start_a := -PI * 0.5
		var sweep_a := TAU * _ratio
		for i in range(segs + 1):
			var a := start_a + sweep_a * (float(i) / float(segs))
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		draw_colored_polygon(pts, Color(0.05, 0.04, 0.06, 0.64))
		draw_arc(c, rad - 1.0, start_a, start_a + sweep_a, segs, Color(1.0, 0.86, 0.44, 0.90), 2.0, true)


# =============================================================================
# 14. Crisp 32x32 Sengoku UI Glyph Loader (ResourceLoader + Direct PNG Fallback)
# =============================================================================

func _load_ui_glyph(filename: String) -> Texture2D:
	if filename.is_empty():
		return null
	if _ui_glyph_cache.has(filename):
		return _ui_glyph_cache[filename] as Texture2D

	var res_path: String = filename if filename.begins_with("res://") else ("res://assets/icons/ui/" + filename)
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_ui_glyph_cache[filename] = tex
	return tex


func _refresh_top_demon_cap_pill(lp: Dictionary) -> void:
	if _demon_cap_pill == null or _lbl_demon_cap == null or world == null:
		return
	var align: float = float(lp.get("alignment", 0.0))
	var oni_val: float = float(lp.get("oni_karma", maxf(0.0, -align)))
	var d_cnt: int = int(lp.get("demon_count", -1))
	if d_cnt < 0:
		# Fallback count from live snapshot if sim bridge hasn't populated demon_count yet
		d_cnt = 0
		var snap: Dictionary = world.latest_snapshot
		var ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
		var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
		var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
		var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
		for i in range(ids.size()):
			if teams[i] == world.local_team and hps[i] > 0.0 and kinds[i] >= 18 and kinds[i] <= 21:
				d_cnt += 1
	var d_cap: int = int(lp.get("demon_cap", 0))
	if d_cap <= 0:
		d_cap = 20 if oni_val >= 500.0 else 15

	var has_demon_barracks: bool = false
	var bldgs := world.get_all_building_records()
	for bid_var in bldgs.keys():
		var brec: Dictionary = bldgs[int(bid_var)]
		if int(brec.get("team", -1)) == world.local_team and int(brec.get("kind", -1)) == 17:
			has_demon_barracks = true
			break

	var show_pill: bool = (d_cnt > 0) or has_demon_barracks or (align <= -100.0) or (oni_val >= 100.0)
	_demon_cap_pill.visible = show_pill
	if not show_pill:
		return

	_lbl_demon_cap.text = "%d/%d" % [d_cnt, d_cap]
	var is_full: bool = d_cnt >= d_cap
	var is_oni_500: bool = (d_cap >= 20) or (oni_val > 500.0)
	if is_full:
		_lbl_demon_cap.add_theme_color_override("font_color", Color(1.0, 0.34, 0.30))
		if _demon_cap_pill_sb != null:
			_demon_cap_pill_sb.border_color = Color(0.98, 0.28, 0.24, 0.98)
			_demon_cap_pill_sb.bg_color = Color(0.24, 0.055, 0.065, 0.96)
	elif is_oni_500:
		_lbl_demon_cap.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
		if _demon_cap_pill_sb != null:
			_demon_cap_pill_sb.border_color = Color(0.98, 0.72, 0.26, 0.96)
			_demon_cap_pill_sb.bg_color = Color(0.20, 0.078, 0.056, 0.95)
	else:
		_lbl_demon_cap.add_theme_color_override("font_color", Color(0.98, 0.70, 0.64))
		if _demon_cap_pill_sb != null:
			_demon_cap_pill_sb.border_color = Color(0.86, 0.28, 0.24, 0.86)
			_demon_cap_pill_sb.bg_color = Color(0.165, 0.052, 0.068, 0.94)

	var status_txt: String
	var status_col: Color
	if is_full:
		status_txt = "Лимит демонов заполнен (%d / %d)" % [d_cnt, d_cap]
		status_col = Color(1.0, 0.42, 0.36)
	elif is_oni_500:
		status_txt = "Печать Они > 500 активна · Лимит 20 (%d / 20) · +2 к лимиту вида (5 → 7)" % d_cnt
		status_col = COL_GOLD_BRIGHT
	else:
		status_txt = "Доступно демонов: %d из %d" % [maxi(0, d_cap - d_cnt), d_cap]
		status_col = Color(0.96, 0.74, 0.66)

	_bind_smart_tooltip(_demon_cap_pill, {
		"title": "Лимит армии демонов Они",
		"kanji": "鬼",
		"icon": "ic_fire.png",
		"status": status_txt,
		"status_col": status_col,
		"body": "Базовый лимит армии демонов — 15 на клан (по 5 каждого вида).\nПри Карме Они 500 лимит армии демонов повышается 15→20: +2 к лимиту каждого вида (5 → 7), если карма Они выше 500, а также даются +350 Золота и 3 элитных демона у усадьбы (Дзёрогумо, Ондэко и Суииба), запас кармы копится до 600.\nЕсли Карма Они опустится ниже 500 — лимит вернётся к 15 (новейшие демоны сверх 15 погибнут), а дарованные бонусные демоны перейдут на сторону врага!",
	})


# =============================================================================
# 15. Left-Side Camera Reset Control (Angle/Zoom Reset + Shift/Double-Click Home)
# =============================================================================

func _build_left_camera_reset_button() -> void:
	_cam_reset_btn = Button.new()
	_cam_reset_btn.name = "LeftCameraResetButton"
	_cam_reset_btn.anchor_left = 0.0
	_cam_reset_btn.anchor_right = 0.0
	_cam_reset_btn.anchor_top = 0.0
	_cam_reset_btn.anchor_bottom = 0.0
	_cam_reset_btn.offset_left = 12.0
	_cam_reset_btn.offset_right = 136.0
	_cam_reset_btn.offset_top = 314.0
	_cam_reset_btn.offset_bottom = 350.0
	_cam_reset_btn.custom_minimum_size = Vector2(124.0, 36.0)
	_cam_reset_btn.focus_mode = Control.FOCUS_NONE
	_cam_reset_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_button_styles(_cam_reset_btn, Color(0.088, 0.078, 0.098, 0.95), COL_GOLD_LINE, 8, 1, 10, 5, false)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_right = -10.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cam_reset_btn.add_child(row)

	var ic_tex := _load_ui_glyph("ic_camera.png")
	if ic_tex != null:
		var ic := TextureRect.new()
		ic.texture = ic_tex
		ic.custom_minimum_size = Vector2(20.0, 20.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

	var lbl := Label.new()
	lbl.text = "Камера"
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(lbl, 13, COL_GOLD_BRIGHT)
	row.add_child(lbl)

	_bind_smart_tooltip(_cam_reset_btn, {
		"title": "Сброс камеры",
		"kanji": "視点",
		"hotkey": "Home",
		"icon": "ic_camera.png",
		"body": "ЛКМ — вернуть удобный угол и отдаление по умолчанию.\nShift + ЛКМ или двойной клик — сбросить ракурс и перенести камеру к Главной усадьбе.",
	})
	_cam_reset_btn.pressed.connect(_on_cam_reset_pressed)
	_root.add_child(_cam_reset_btn)


func _on_cam_reset_pressed() -> void:
	var now_ms: int = Time.get_ticks_msec()
	var is_double: bool = (now_ms - _cam_reset_last_click_ms) <= 360
	_cam_reset_last_click_ms = now_ms
	var center_tc: bool = is_double or Input.is_key_pressed(KEY_SHIFT)
	_trigger_camera_reset(center_tc)
	_play_click()


func _trigger_camera_reset(center_on_tc: bool) -> void:
	if cam_input == null:
		return
	if cam_input.has_method("reset_camera_default"):
		cam_input.call("reset_camera_default", center_on_tc)
		return
	cam_input.target_yaw = 0.785398
	cam_input._user_pitch_offset = 0.0
	cam_input.target_dist = 44.0
	cam_input.target_pitch = 0.72
	if center_on_tc and world != null:
		var base_pos: Vector3 = world.get_local_base_position()
		var bldgs := world.get_all_building_records()
		for bid_var in bldgs.keys():
			var brec: Dictionary = bldgs[int(bid_var)]
			if int(brec.get("team", -1)) == world.local_team and int(brec.get("kind", -1)) == 0:
				base_pos = brec.get("pos", base_pos) as Vector3
				break
		cam_input.jump_to_world(base_pos)


# =============================================================================
# 16. Collapsible Clan Scroll Dossier Popup & High-Utility Idle Clan Quick-Stats
# =============================================================================

func _make_idle_clan_stat_pill(
	parent: Control,
	title_txt: String,
	hotkey_txt: String,
	glyph_name: String,
	val_col: Color,
	tip_payload: Dictionary,
	callback: Callable
) -> Label:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 30.0)
	btn.clip_contents = true
	_apply_button_styles(btn, Color(0.095, 0.086, 0.110, 0.94), COL_GOLD_SOFT, 6, 1, 6, 3, false)
	_bind_smart_tooltip(btn, tip_payload)
	btn.pressed.connect(callback)
	parent.add_child(btn)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 7.0
	hb.offset_right = -6.0
	hb.offset_top = 2.0
	hb.offset_bottom = -2.0
	hb.add_theme_constant_override("separation", 5)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	var gtex := _load_ui_glyph(glyph_name)
	if gtex != null:
		var ic := TextureRect.new()
		ic.texture = gtex
		ic.custom_minimum_size = Vector2(15.0, 15.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ic)

	var k_lbl := Label.new()
	k_lbl.text = title_txt
	k_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	k_lbl.clip_text = true
	k_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k_lbl.add_theme_font_size_override("font_size", 11)
	k_lbl.add_theme_color_override("font_color", COL_IVORY)
	hb.add_child(k_lbl)

	var v_lbl := Label.new()
	v_lbl.text = "0"
	v_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(v_lbl, 12, val_col)
	hb.add_child(v_lbl)

	if not hotkey_txt.is_empty():
		var hk := Label.new()
		hk.text = "[%s]" % hotkey_txt
		hk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hk.add_theme_font_size_override("font_size", 9)
		hk.add_theme_color_override("font_color", COL_MUTED)
		hb.add_child(hk)

	return v_lbl


func _set_idle_clan_mode(active: bool) -> void:
	_is_idle_clan_view = active
	if _sel_portrait_btn != null:
		_sel_portrait_btn.visible = active
	if _clan_scroll_btn != null:
		_clan_scroll_btn.visible = active
	if _sel_clan_quick_box != null:
		_sel_clan_quick_box.visible = active
	if not active:
		_close_clan_scroll_popup()


func _refresh_idle_clan_quick_stats(lp: Dictionary, snap: Dictionary) -> void:
	if world == null or _sel_clan_quick_box == null:
		return
	var age: int = clampi(int(lp.get("age", 1)), 1, 4)
	var am: Dictionary = AGE_META[age]
	if _clan_era_pill_lbl != null:
		_clan_era_pill_lbl.text = "Эпоха %s · %s %s" % [str(am["roman"]), str(am["kanji"]), str(am["name"])]

	var align: float = float(lp.get("alignment", 0.0))
	var k_val: int = int(round(clampf(float(lp.get("kitsune_karma", maxf(0.0, align))), 0.0, 500.0)))
	var o_val: int = int(round(clampf(float(lp.get("oni_karma", maxf(0.0, -align))), 0.0, 500.0)))
	if _clan_karma_pill_lbl != null:
		if k_val > o_val + 10:
			_clan_karma_pill_lbl.text = "狐 Свет %d" % k_val
			_clan_karma_pill_lbl.add_theme_color_override("font_color", COL_KITSUNE)
		elif o_val > k_val + 10:
			_clan_karma_pill_lbl.text = "鬼 Они %d" % o_val
			_clan_karma_pill_lbl.add_theme_color_override("font_color", COL_ONI)
		else:
			_clan_karma_pill_lbl.text = "Баланс"
			_clan_karma_pill_lbl.add_theme_color_override("font_color", COL_MUTED)

	var tc_cnt: int = 0
	var bldgs := world.get_all_building_records()
	for bid_var in bldgs.keys():
		var brec: Dictionary = bldgs[int(bid_var)]
		if int(brec.get("team", -1)) == world.local_team and int(brec.get("kind", -1)) == 0:
			tc_cnt += 1
	if _clan_quick_tc_val != null:
		_clan_quick_tc_val.text = str(maxi(tc_cnt, 0))

	var idle_cnt: int = _get_local_idle_villager_ids().size()
	if _clan_quick_idle_val != null:
		_clan_quick_idle_val.text = str(idle_cnt)
		_clan_quick_idle_val.add_theme_color_override("font_color", COL_GOLD_BRIGHT if idle_cnt > 0 else COL_MUTED)

	var army_cnt: int = _get_local_military_ids().size()
	if _clan_quick_army_val != null:
		_clan_quick_army_val.text = str(army_cnt)
		_clan_quick_army_val.add_theme_color_override("font_color", Color(0.98, 0.72, 0.48) if army_cnt > 0 else COL_MUTED)

	var sites := _collect_sacred_sites_list(snap)
	var owned_sites: int = 0
	for s_var in sites:
		if s_var is Dictionary and int((s_var as Dictionary).get("owner_team", -1)) == world.local_team:
			owned_sites += 1
	var total_sites: int = maxi(sites.size(), 3)
	if _clan_quick_torii_val != null:
		_clan_quick_torii_val.text = "%d/%d" % [owned_sites, total_sites]
		_clan_quick_torii_val.add_theme_color_override("font_color", COL_GOLD_BRIGHT if owned_sites > 0 else COL_IVORY)


func _build_clan_scroll_dossier_popup() -> void:
	_clan_scroll_popup = PanelContainer.new()
	_clan_scroll_popup.name = "ClanScrollDossierPopup"
	_clan_scroll_popup.visible = false
	_clan_scroll_popup.z_index = 95
	_clan_scroll_popup.custom_minimum_size = Vector2(368.0, 0.0)
	_clan_scroll_popup.mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.056, 0.049, 0.066, 0.975)
	sb.border_color = COL_GOLD_LINE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0.0, 5.0)
	_clan_scroll_popup.add_theme_stylebox_override("panel", sb)
	_root.add_child(_clan_scroll_popup)

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(336.0, 0.0)
	vb.add_theme_constant_override("separation", 9)
	_clan_scroll_popup.add_child(vb)

	# Header: Clan Mon + Name & Kanji + Close button
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)

	var mon_badge := _make_ink_icon_badge("icons/civ_oda.png", 56.0, 48.0, COL_GOLD_BRIGHT, false, false)
	_clan_popup_portrait = mon_badge["icon"] as TextureRect
	hdr.add_child(mon_badge["frame"])

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_v.add_theme_constant_override("separation", 2)
	hdr.add_child(title_v)

	_clan_popup_name_lbl = Label.new()
	_clan_popup_name_lbl.text = "Клан Сэнгоку"
	_clan_popup_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_display_label(_clan_popup_name_lbl, 17, COL_GOLD_BRIGHT, false)
	title_v.add_child(_clan_popup_name_lbl)

	_clan_popup_sub_lbl = Label.new()
	_clan_popup_sub_lbl.text = "Свиток клана"
	_clan_popup_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clan_popup_sub_lbl.add_theme_font_size_override("font_size", 12)
	_clan_popup_sub_lbl.add_theme_color_override("font_color", COL_MUTED)
	title_v.add_child(_clan_popup_sub_lbl)

	var close_btn := _make_compact_btn("✕", "", Vector2(28, 28), COL_VERMILION_BG, 13, false, false)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_bind_smart_tooltip(close_btn, { "title": "Закрыть свиток", "hotkey": "Esc" })
	close_btn.pressed.connect(func() -> void:
		_close_clan_scroll_popup()
		_play_click()
	)
	hdr.add_child(close_btn)

	vb.add_child(_make_hairline_h(Color(0.84, 0.69, 0.38, 0.50)))

	# Full Clan Historical Lore
	_clan_popup_desc_lbl = Label.new()
	_clan_popup_desc_lbl.custom_minimum_size = Vector2(336.0, 0.0)
	_clan_popup_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clan_popup_desc_lbl.add_theme_font_size_override("font_size", 13)
	_clan_popup_desc_lbl.add_theme_color_override("font_color", COL_IVORY)
	_clan_popup_desc_lbl.add_theme_constant_override("line_spacing", 3)
	vb.add_child(_clan_popup_desc_lbl)

	# Bonuses Section
	var b_hdr := Label.new()
	b_hdr.text = "ОСОБЕННОСТИ И БОНУСЫ КЛАНА"
	JapaneseUiTheme.style_ui_bold_label(b_hdr, 11, COL_GOLD_BRIGHT)
	vb.add_child(b_hdr)

	_clan_popup_bonuses_box = VBoxContainer.new()
	_clan_popup_bonuses_box.add_theme_constant_override("separation", 4)
	vb.add_child(_clan_popup_bonuses_box)

	# Unique Unit Showcase Card
	_clan_popup_unit_panel = PanelContainer.new()
	_clan_popup_unit_panel.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.095, 0.085, 0.115, 0.96), COL_GOLD_SOFT, 7, 1, 10, 7))
	vb.add_child(_clan_popup_unit_panel)

	var urow := HBoxContainer.new()
	urow.add_theme_constant_override("separation", 10)
	_clan_popup_unit_panel.add_child(urow)

	var ubadge := _make_ink_icon_badge("icons/unit_samurai.png", 44.0, 38.0, COL_GOLD_LINE, false, false)
	_clan_popup_unit_icon = ubadge["icon"] as TextureRect
	urow.add_child(ubadge["frame"])

	var uv := VBoxContainer.new()
	uv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	uv.add_theme_constant_override("separation", 2)
	urow.add_child(uv)

	_clan_popup_unit_name = Label.new()
	_clan_popup_unit_name.text = "Уникальный воин"
	JapaneseUiTheme.style_ui_bold_label(_clan_popup_unit_name, 13, COL_GOLD_BRIGHT)
	uv.add_child(_clan_popup_unit_name)

	_clan_popup_unit_stats = Label.new()
	_clan_popup_unit_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clan_popup_unit_stats.add_theme_font_size_override("font_size", 11)
	_clan_popup_unit_stats.add_theme_color_override("font_color", COL_IVORY)
	uv.add_child(_clan_popup_unit_stats)


func _toggle_clan_scroll_popup() -> void:
	if _clan_scroll_popup == null:
		return
	if _clan_scroll_popup.visible:
		_close_clan_scroll_popup()
	else:
		_open_clan_scroll_popup()


func _open_clan_scroll_popup() -> void:
	if _clan_scroll_popup == null or world == null:
		return
	_hide_smart_tooltip()
	_populate_clan_scroll_popup()
	_clan_scroll_popup.visible = true
	_clan_scroll_popup.reset_size()
	_position_clan_scroll_popup()
	call_deferred("_position_clan_scroll_popup")

	if _clan_popup_tween != null and _clan_popup_tween.is_valid():
		_clan_popup_tween.kill()
	_clan_scroll_popup.modulate.a = 0.0
	var end_y: float = _clan_scroll_popup.position.y
	_clan_scroll_popup.position.y = end_y + 6.0
	_clan_popup_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_clan_popup_tween.tween_property(_clan_scroll_popup, "modulate:a", 1.0, 0.12)
	_clan_popup_tween.tween_property(_clan_scroll_popup, "position:y", end_y, 0.12)


func _close_clan_scroll_popup() -> void:
	if _clan_scroll_popup == null or not _clan_scroll_popup.visible:
		return
	if _clan_popup_tween != null and _clan_popup_tween.is_valid():
		_clan_popup_tween.kill()
	_clan_scroll_popup.visible = false


func _populate_clan_scroll_popup() -> void:
	if world == null:
		return
	var lp := world.get_local_player_dict()
	var civ_key: String = str(lp.get("civ", "oda"))
	if civ_key == _clan_popup_civ_loaded and not _clan_popup_desc_lbl.text.is_empty():
		return
	_clan_popup_civ_loaded = civ_key

	var cmeta := _find_civ_meta_by_key(civ_key)
	var ctex := _load_icon(str(cmeta.get("banner_icon", "icons/civ_oda.png")))
	if ctex != null and _clan_popup_portrait != null:
		_clan_popup_portrait.texture = ctex
	var cname: String = Loc.meta_name(cmeta)
	if cname.is_empty():
		cname = Loc.t("Клан Сэнгоку", "Sengoku Clan")
	var ckanji: String = str(cmeta.get("kanji", "戦国"))
	_clan_popup_name_lbl.text = "%s · %s" % [cname, ckanji]
	_clan_popup_sub_lbl.text = Loc.translate_text(str(cmeta.get("subtitle", "Благородный дом Сэнгоку")))
	var cdesc: String = Loc.meta_desc(cmeta).strip_edges()
	_clan_popup_desc_lbl.text = cdesc if not cdesc.is_empty() else Loc.t("Воинственный клан эпохи Сэнгоку, стремящийся объединить земли Ками но Куни.", "Warrior clan of the Sengoku era striving to unite the lands of Kami no Kuni.")

	for ch in _clan_popup_bonuses_box.get_children():
		ch.queue_free()

	var bonuses: Array = []
	var raw_b: Variant = cmeta.get("bonuses", [])
	if raw_b is Array:
		bonuses = raw_b as Array
	if bonuses.is_empty():
		var ust: String = str(cmeta.get("unique_strength", "")).strip_edges()
		if not ust.is_empty():
			bonuses.append(ust)
	for b_item in bonuses:
		var b_str: String = Loc.translate_text(str(b_item).strip_edges())
		if b_str.is_empty():
			continue
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 6)
		var dot := Label.new()
		dot.text = "◆"
		dot.add_theme_font_size_override("font_size", 10)
		dot.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		brow.add_child(dot)
		var blbl := Label.new()
		blbl.text = b_str
		blbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		blbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blbl.add_theme_font_size_override("font_size", 12)
		blbl.add_theme_color_override("font_color", COL_HEADING)
		brow.add_child(blbl)
		_clan_popup_bonuses_box.add_child(brow)

	var ukey: String = str(cmeta.get("unique_unit", "")).strip_edges()
	var umeta := _find_unit_meta_by_key(ukey) if not ukey.is_empty() else {}
	if not umeta.is_empty():
		_clan_popup_unit_panel.visible = true
		var utex := _load_icon(str(umeta.get("icon_path", "icons/unit_samurai.png")))
		if utex != null:
			_clan_popup_unit_icon.texture = utex
		var u_nm := Loc.meta_name(umeta)
		if u_nm.is_empty():
			u_nm = ukey
		_clan_popup_unit_name.text = Loc.t("Уникальный воин · %s", "Unique Unit · %s") % u_nm
		var ustats: String = Loc.t("HP %.0f  ·  АТК %.0f  ·  БРН %.0f/%.0f", "HP %.0f  ·  ATK %.0f  ·  ARM %.0f/%.0f") % [
			float(umeta.get("max_hp", umeta.get("hp", 0.0))),
			float(umeta.get("attack", 0.0)),
			float(umeta.get("melee_armor", 0.0)),
			float(umeta.get("pierce_armor", 0.0)),
		]
		var udesc: String = Loc.meta_desc(umeta).strip_edges()
		var u_strong_vs: String = _format_unit_strong_vs(umeta)
		var u_lines := PackedStringArray([ustats])
		if not udesc.is_empty():
			u_lines.append(udesc)
		if not u_strong_vs.is_empty():
			u_lines.append(u_strong_vs)
		_clan_popup_unit_stats.text = "\n".join(u_lines)
	else:
		_clan_popup_unit_panel.visible = false


func _position_clan_scroll_popup() -> void:
	if _clan_scroll_popup == null or not _clan_scroll_popup.visible:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vp_sz: Vector2 = vp.get_visible_rect().size
	_clan_scroll_popup.reset_size()
	var pop_sz: Vector2 = _clan_scroll_popup.get_combined_minimum_size()
	pop_sz.x = clampf(pop_sz.x, 356.0, 392.0)
	_clan_scroll_popup.size = pop_sz

	var anchor_rect: Rect2
	if _sel_pane != null and _sel_pane.is_visible_in_tree():
		anchor_rect = _sel_pane.get_global_rect()
	elif _center_dock != null:
		anchor_rect = _center_dock.get_global_rect()
	else:
		anchor_rect = Rect2(Vector2(240.0, vp_sz.y - 220.0), Vector2(304.0, 196.0))

	var px: float = clampf(anchor_rect.position.x - 6.0, 14.0, maxf(14.0, vp_sz.x - pop_sz.x - 14.0))
	var py: float = clampf(anchor_rect.position.y - pop_sz.y - 16.0, 74.0, maxf(74.0, vp_sz.y - pop_sz.y - 14.0))
	_clan_scroll_popup.position = Vector2(px, py)


# =============================================================================
# 17. Squad Commander Summon ("Командир · 旗")
# =============================================================================

func _is_commander_eligible_kind(kind: int) -> bool:
	return kind in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 18, 19, 20, 21]


func _get_primary_commander_candidate() -> Dictionary:
	if world == null or world.selected_unit_ids.is_empty():
		return {}
	for uid in world.selected_unit_ids:
		var rec := world.get_unit_record(uid)
		if rec.is_empty() or int(rec.get("team", -1)) != world.local_team:
			continue
		var kind: int = int(rec.get("kind", -1))
		if _is_commander_eligible_kind(kind):
			var meta: Dictionary = world.units_meta[kind] if kind >= 0 and kind < world.units_meta.size() else {}
			return { "uid": uid, "kind": kind, "meta": meta }
	return {}


func _compute_commander_cost_dict(meta: Dictionary) -> Dictionary:
	if _is_training_mode():
		return { "wood": 0, "food": 0, "gold": 0, "stone": 0, "pop_cost": int(meta.get("pop_cost", 1)) }
	return {
		"wood": int(ceil(float(meta.get("wood", 0)) * 1.45 / 5.0) * 5.0),
		"food": int(ceil(float(meta.get("food", 0)) * 1.45 / 5.0) * 5.0),
		"gold": int(ceil(float(meta.get("gold", 0)) * 1.45 / 5.0) * 5.0) + 20,
		"stone": int(ceil(float(meta.get("stone", 0)) * 1.45 / 5.0) * 5.0),
		"pop_cost": int(meta.get("pop_cost", 1)),
	}


func _make_commander_building_tile(
	bid: int,
	cmd_unit_key: String,
	cmd_meta: Dictionary,
	has_commander: bool,
	cmd_cd: float
) -> Button:
	var cmd_costs := _compute_commander_cost_dict(cmd_meta)
	var cmd_uname: String = str(cmd_meta.get("name", "Воин"))
	var is_blocked: bool = has_commander or (cmd_cd > 0.5)

	var b := Button.new()
	b.custom_minimum_size = Vector2(174.0, 56.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	b.disabled = is_blocked
	_apply_button_styles(b, Color(0.24, 0.165, 0.065, 0.96), COL_GOLD_BRIGHT if not is_blocked else COL_GOLD_SOFT, 7, 2 if not is_blocked else 1, 7, 5, not is_blocked)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 7
	hb.offset_right = -7
	hb.offset_top = 4
	hb.offset_bottom = -4
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)

	var ctex := _load_ui_glyph("cmd_commander.png")
	if ctex == null:
		ctex = _load_icon(str(cmd_meta.get("icon_path", "icons/unit_samurai.png")))
	var badge := JapaneseUiTheme.make_woodblock_portrait(ctex, 46.0, 42.0, COL_GOLD_BRIGHT, false, is_blocked)
	hb.add_child(badge["frame"])

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)

	var is_daimyo_cmd: bool = (cmd_unit_key == "daimyo")
	var t_lbl := Label.new()
	t_lbl.text = "Генерал Даймё" if is_daimyo_cmd else "Командир отряда"
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.clip_text = true
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	JapaneseUiTheme.style_ui_bold_label(t_lbl, 13, Color(0.68, 0.60, 0.46, 0.84) if is_blocked else COL_GOLD_BRIGHT)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)

	var cost_row := _make_cost_pills_row(cmd_costs, "", COL_GOLD_BRIGHT, true, false)
	cost_row.visible = not is_blocked
	vb.add_child(cost_row)

	var st_lbl := Label.new()
	st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_lbl.clip_text = true
	st_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	JapaneseUiTheme.style_ui_bold_label(st_lbl, 12, Color(0.98, 0.84, 0.44))
	st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_lbl.visible = is_blocked
	vb.add_child(st_lbl)

	var dim_rect := ColorRect.new()
	dim_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim_rect.color = Color(0.03, 0.025, 0.035, 0.46)
	dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim_rect.visible = is_blocked
	b.add_child(dim_rect)

	b.set_meta("_cmd_title_lbl", t_lbl)
	b.set_meta("_cmd_cost_row", cost_row)
	b.set_meta("_cmd_status_lbl", st_lbl)
	b.set_meta("_cmd_dim_rect", dim_rect)
	b.set_meta("_cmd_unit_key", cmd_unit_key)
	b.set_meta("_cmd_unit_name", cmd_uname)
	b.set_meta("_cmd_costs", cmd_costs)
	b.set_meta("_cmd_pop", int(cmd_meta.get("pop_cost", 1)))
	b.set_meta("_cmd_strong_vs", _format_unit_strong_vs(cmd_meta))
	b.set_meta("_cmd_last_sig", "")

	var cap_bid: int = bid
	var cap_ukey: String = cmd_unit_key
	b.pressed.connect(func() -> void:
		if _is_net_client():
			_send_net_cmd("summon_commander_building", [cap_bid, cap_ukey])
		elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdSummonCommanderFromBuilding"):
			world.sim_bridge.call("CmdSummonCommanderFromBuilding", cap_bid, cap_ukey)
		_play_click()
	)
	return b


func _update_commander_building_btn_live(lp: Dictionary) -> void:
	if _btn_commander == null or not is_instance_valid(_btn_commander):
		return
	var has_cmd: bool = bool(lp.get("has_commander", false))
	var cmd_cd: float = float(lp.get("commander_cd", 0.0))
	var cd_sec: int = int(ceil(cmd_cd)) if cmd_cd > 0.5 else 0
	var sig := "%d_%d" % [1 if has_cmd else 0, cd_sec]
	if str(_btn_commander.get_meta("_cmd_last_sig", "")) == sig:
		return
	_btn_commander.set_meta("_cmd_last_sig", sig)

	var is_blocked: bool = has_cmd or (cmd_cd > 0.5)
	_btn_commander.disabled = is_blocked
	_apply_button_styles(_btn_commander, Color(0.24, 0.165, 0.065, 0.96), COL_GOLD_BRIGHT if not is_blocked else COL_GOLD_SOFT, 7, 2 if not is_blocked else 1, 7, 5, not is_blocked)

	var t_lbl: Label = _btn_commander.get_meta("_cmd_title_lbl", null) as Label
	var cost_row: Control = _btn_commander.get_meta("_cmd_cost_row", null) as Control
	var st_lbl: Label = _btn_commander.get_meta("_cmd_status_lbl", null) as Label
	var dim_rect: ColorRect = _btn_commander.get_meta("_cmd_dim_rect", null) as ColorRect

	if t_lbl != null:
		t_lbl.add_theme_color_override("font_color", Color(0.68, 0.60, 0.46, 0.84) if is_blocked else COL_GOLD_BRIGHT)
	if cost_row != null:
		cost_row.visible = not is_blocked
	if dim_rect != null:
		dim_rect.visible = is_blocked

	var st_text: String = ""
	var st_col: Color = COL_SPIRIT
	if has_cmd:
		st_text = "Активен (1/1)"
		st_col = Color(0.98, 0.84, 0.44)
	elif cmd_cd > 0.5:
		st_text = "Откат %d:%02d" % [int(cmd_cd) / 60, int(cmd_cd) % 60]
		st_col = Color(0.98, 0.60, 0.40)

	if st_lbl != null:
		st_lbl.visible = is_blocked
		st_lbl.text = st_text
		st_lbl.add_theme_color_override("font_color", st_col)

	var cmd_ukey: String = str(_btn_commander.get_meta("_cmd_unit_key", ""))
	var is_daimyo_cmd: bool = (cmd_ukey == "daimyo")
	var cmd_uname: String = str(_btn_commander.get_meta("_cmd_unit_name", "Воин"))
	var cmd_costs: Dictionary = _btn_commander.get_meta("_cmd_costs", {}) as Dictionary
	var cmd_pop: int = int(_btn_commander.get_meta("_cmd_pop", 1))
	var cmd_strong_vs: String = str(_btn_commander.get_meta("_cmd_strong_vs", "")).strip_edges()
	var cmd_body: String = "Призывает единственного Генерала Даймё клана (макс. 1 командир, перезарядка 5 мин.) в золотой броне с флагом Сасимоно (+30% HP). Единственный носитель Ауры Бусидо (12м): +20% урон, +10% скорость и +1 броня ближайшим воинам." if is_daimyo_cmd else "Призывает единственного Командира клана (макс. 1, перезарядка 5 мин.) в золотой генеральской броне с флагом Сасимоно (+30% HP). Видимая золотая аура (10.5м) усиливает всех ближайших воинов: +15% урон, +10% скорость, +1 броня."
	if not cmd_strong_vs.is_empty():
		cmd_body += "\n" + cmd_strong_vs
	var tip_payload: Dictionary = {
		"title": "Генерал Даймё" if is_daimyo_cmd else ("Командир отряда · %s" % cmd_uname),
		"kanji": "旗",
		"icon": "cmd_commander.png",
		"costs": cmd_costs,
		"pop": cmd_pop,
		"cd": 300,
		"body": cmd_body,
	}
	if has_cmd:
		tip_payload["status"] = "Активен (1/1) · Максимум 1 командир на клан"
		tip_payload["status_col"] = Color(0.98, 0.84, 0.44)
	elif cmd_cd > 0.5:
		tip_payload["status"] = "Перезарядка: %d:%02d" % [int(cmd_cd) / 60, int(cmd_cd) % 60]
		tip_payload["status_col"] = Color(0.98, 0.60, 0.40)
	elif _is_training_mode():
		tip_payload["status"] = "Бесплатно · Режим тренировки"
		tip_payload["status_col"] = COL_SPIRIT
	_bind_smart_tooltip(_btn_commander, tip_payload)


func _cmd_summon_squad_commander(primary_uid: int) -> void:
	if world == null or primary_uid < 0:
		return
	var triggered: bool = false
	if _is_net_client():
		_send_net_cmd("summon_squad_commander", [primary_uid])
		triggered = true
	elif world.sim_bridge != null and world.sim_bridge.has_method("CmdSummonSquadCommander"):
		world.sim_bridge.call("CmdSummonSquadCommander", primary_uid)
		triggered = true
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play("war_cry" if triggered else "ui_click", -4.0, 0.05, 80)


# =============================================================================
# 18. Minimap Tactical Alert Sonar Pings (2.4s Expanding Rings)
# =============================================================================

func add_minimap_ping(world_pos: Vector3, col: Color = COL_ONI) -> void:
	if _minimap_ping_overlay == null:
		return
	_minimap_ping_overlay.add_ping(world_pos, col, 2.4)
	_minimap_pings = _minimap_ping_overlay.pings


func _on_tactical_ping(world_pos: Vector3, col_or_kind: Variant = null, extra: Variant = null) -> void:
	var ping_col: Color = COL_ONI
	if col_or_kind is Color:
		ping_col = col_or_kind as Color
	elif col_or_kind is String:
		var ks: String = str(col_or_kind).to_lower()
		if ks.contains("gold") or ks.contains("spot") or ks.contains("sacred") or ks.contains("warn") or ks.contains("rally"):
			ping_col = COL_GOLD_BRIGHT
		elif ks.contains("ally") or ks.contains("heal") or ks.contains("green"):
			ping_col = Color(0.36, 0.92, 0.58, 1.0)
	if extra is Color:
		ping_col = extra as Color
	add_minimap_ping(world_pos, ping_col)


# =============================================================================
# 19. Floating Building Placement Cursor Status Pill (wired to RtsCameraInput)
# =============================================================================

func _build_build_cursor_pill() -> void:
	_build_cursor_pill = PanelContainer.new()
	_build_cursor_pill.name = "BuildPlacementCursorPill"
	_build_cursor_pill.visible = false
	_build_cursor_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_cursor_pill.z_index = 180

	_build_cursor_pill_sb = _make_lacquer_style(Color(0.055, 0.085, 0.068, 0.95), Color(0.36, 0.88, 0.56, 0.94), 8, 2, 11, 5)
	_build_cursor_pill_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_build_cursor_pill_sb.shadow_size = 8
	_build_cursor_pill_sb.shadow_offset = Vector2(0.0, 3.0)
	_build_cursor_pill.add_theme_stylebox_override("panel", _build_cursor_pill_sb)
	_root.add_child(_build_cursor_pill)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_cursor_pill.add_child(hb)

	_build_pill_icon_lbl = Label.new()
	_build_pill_icon_lbl.text = "✓"
	_build_pill_icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_build_pill_icon_lbl, 13, Color(0.42, 0.94, 0.62))
	hb.add_child(_build_pill_icon_lbl)

	_build_pill_status_lbl = Label.new()
	_build_pill_status_lbl.text = "Готово · [R] поворот"
	_build_pill_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_build_pill_status_lbl, 12, COL_HEADING)
	hb.add_child(_build_pill_status_lbl)

	_build_pill_sep = _make_hairline_v(COL_GOLD_SOFT)
	_build_pill_sep.visible = false
	hb.add_child(_build_pill_sep)

	_build_pill_cost_lbl = Label.new()
	_build_pill_cost_lbl.text = ""
	_build_pill_cost_lbl.visible = false
	_build_pill_cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_build_pill_cost_lbl, 12, COL_GOLD_BRIGHT)
	hb.add_child(_build_pill_cost_lbl)


func _on_build_preview_changed(valid: bool, reason: String, cost_text: String, screen_pos: Vector2) -> void:
	if _build_cursor_pill == null or not _hud_visible:
		return
	var r_clean: String = reason.strip_edges()
	if r_clean == "__hide__":
		_hide_build_cursor_pill()
		return
	if cam_input != null and cam_input.input_mode != RtsCameraInput.InputMode.BUILD:
		_hide_build_cursor_pill()
		return

	if valid:
		_build_cursor_pill_sb.bg_color = Color(0.055, 0.088, 0.070, 0.95)
		_build_cursor_pill_sb.border_color = Color(0.38, 0.88, 0.58, 0.95)
		_build_pill_icon_lbl.text = "✓"
		_build_pill_icon_lbl.add_theme_color_override("font_color", Color(0.46, 0.96, 0.64))
		_build_pill_status_lbl.text = r_clean if not r_clean.is_empty() else "Готово · [R] поворот"
		_build_pill_status_lbl.add_theme_color_override("font_color", COL_HEADING)
	else:
		_build_cursor_pill_sb.bg_color = Color(0.148, 0.048, 0.054, 0.96)
		_build_cursor_pill_sb.border_color = Color(0.92, 0.30, 0.26, 0.96)
		_build_pill_icon_lbl.text = "✕"
		_build_pill_icon_lbl.add_theme_color_override("font_color", Color(1.0, 0.44, 0.38))
		_build_pill_status_lbl.text = r_clean if not r_clean.is_empty() else "Нельзя построить здесь"
		_build_pill_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.80))

	var c_clean: String = cost_text.strip_edges()
	var has_cost: bool = not c_clean.is_empty()
	_build_pill_sep.visible = has_cost
	_build_pill_cost_lbl.visible = has_cost
	if has_cost:
		_build_pill_cost_lbl.text = c_clean

	_build_cursor_pill.visible = true
	_build_cursor_pill.reset_size()
	var sz: Vector2 = _build_cursor_pill.get_combined_minimum_size()
	var vp := get_viewport()
	if vp == null:
		return
	var vp_sz: Vector2 = vp.get_visible_rect().size
	var px: float = clampf(screen_pos.x - sz.x * 0.5, 12.0, maxf(12.0, vp_sz.x - sz.x - 12.0))
	var py: float = screen_pos.y - sz.y - 28.0
	if py < 72.0:
		py = screen_pos.y + 24.0
	py = clampf(py, 72.0, maxf(72.0, vp_sz.y - sz.y - 12.0))
	_build_cursor_pill.position = Vector2(px, py)


func _hide_build_cursor_pill() -> void:
	if _build_cursor_pill != null:
		_build_cursor_pill.visible = false


# =============================================================================
# 20. Bespoke Anchored Smart Tooltip System (ABOVE Hovered Icons + Inline Icons)
# =============================================================================

func _build_smart_tooltip_system() -> void:
	_smart_tip_host = Control.new()
	_smart_tip_host.name = "SmartTooltipOverlayHost"
	_smart_tip_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_smart_tip_host.theme = JapaneseUiTheme.create_master_theme()
	_smart_tip_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smart_tip_host.z_index = 200
	add_child(_smart_tip_host)

	_smart_tooltip_panel = PanelContainer.new()
	_smart_tooltip_panel.name = "SmartTooltipPanel"
	_smart_tooltip_panel.visible = false
	_smart_tooltip_panel.clip_contents = true
	_smart_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smart_tooltip_panel.custom_minimum_size = Vector2(260.0, 0.0)

	_smart_tooltip_panel_sb = StyleBoxFlat.new()
	_smart_tooltip_panel_sb.bg_color = Color(0.052, 0.046, 0.062, 0.968)
	_smart_tooltip_panel_sb.border_color = COL_GOLD_LINE
	_smart_tooltip_panel_sb.set_border_width_all(2)
	_smart_tooltip_panel_sb.set_corner_radius_all(8)
	_smart_tooltip_panel_sb.content_margin_left = 12
	_smart_tooltip_panel_sb.content_margin_right = 12
	_smart_tooltip_panel_sb.content_margin_top = 9
	_smart_tooltip_panel_sb.content_margin_bottom = 10
	_smart_tooltip_panel_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.62)
	_smart_tooltip_panel_sb.shadow_size = 11
	_smart_tooltip_panel_sb.shadow_offset = Vector2(0.0, 4.0)
	_smart_tooltip_panel.add_theme_stylebox_override("panel", _smart_tooltip_panel_sb)
	_smart_tip_host.add_child(_smart_tooltip_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smart_tooltip_panel.add_child(vb)

	# Row 1: Title + Kanji + Subtle Golden Hotkey Pill
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)

	_smart_tip_title_rtl = RichTextLabel.new()
	_smart_tip_title_rtl.bbcode_enabled = true
	_smart_tip_title_rtl.fit_content = true
	_smart_tip_title_rtl.scroll_active = false
	_smart_tip_title_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_smart_tip_title_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_smart_tip_title_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bold_f := JapaneseUiTheme.get_ui_bold_font()
	var norm_f := JapaneseUiTheme.get_ui_font()
	if bold_f != null:
		_smart_tip_title_rtl.add_theme_font_override("normal_font", bold_f)
		_smart_tip_title_rtl.add_theme_font_override("bold_font", bold_f)
	_smart_tip_title_rtl.add_theme_font_size_override("normal_font_size", 14)
	_smart_tip_title_rtl.add_theme_font_size_override("bold_font_size", 14)
	_smart_tip_title_rtl.add_theme_color_override("default_color", Color("#f6d97e"))
	hdr.add_child(_smart_tip_title_rtl)

	_smart_tip_hk_panel = PanelContainer.new()
	_smart_tip_hk_panel.visible = false
	_smart_tip_hk_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_smart_tip_hk_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smart_tip_hk_panel.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.16, 0.13, 0.08, 0.96), COL_GOLD_BRIGHT, 5, 1, 6, 1))
	hdr.add_child(_smart_tip_hk_panel)

	_smart_tip_hk_lbl = Label.new()
	_smart_tip_hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_smart_tip_hk_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_smart_tip_hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_smart_tip_hk_lbl, 11, COL_GOLD_BRIGHT)
	_smart_tip_hk_panel.add_child(_smart_tip_hk_lbl)

	# Row 2: Burnished Gold Hairline Separator
	_smart_tip_divider = _make_hairline_h(Color(0.84, 0.69, 0.38, 0.45))
	_smart_tip_divider.visible = false
	vb.add_child(_smart_tip_divider)

	# Row 3: Meta / Cost Strip with inline 15x15 icons
	_smart_tip_meta_rtl = RichTextLabel.new()
	_smart_tip_meta_rtl.bbcode_enabled = true
	_smart_tip_meta_rtl.fit_content = true
	_smart_tip_meta_rtl.scroll_active = false
	_smart_tip_meta_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_smart_tip_meta_rtl.visible = false
	_smart_tip_meta_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bold_f != null:
		_smart_tip_meta_rtl.add_theme_font_override("normal_font", bold_f)
		_smart_tip_meta_rtl.add_theme_font_override("bold_font", bold_f)
	_smart_tip_meta_rtl.add_theme_font_size_override("normal_font_size", 12)
	_smart_tip_meta_rtl.add_theme_font_size_override("bold_font_size", 12)
	_smart_tip_meta_rtl.add_theme_color_override("default_color", COL_IVORY)
	vb.add_child(_smart_tip_meta_rtl)

	# Row 4: Optional Live Status / Lock Callout
	_smart_tip_status_lbl = Label.new()
	_smart_tip_status_lbl.visible = false
	_smart_tip_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_smart_tip_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_smart_tip_status_lbl, 12, COL_GOLD_BRIGHT)
	vb.add_child(_smart_tip_status_lbl)

	# Row 5: Thoughtful Enriched Body Description (warm ivory #f2e9d8, line_separation 3)
	_smart_tip_body_rtl = RichTextLabel.new()
	_smart_tip_body_rtl.bbcode_enabled = true
	_smart_tip_body_rtl.fit_content = true
	_smart_tip_body_rtl.scroll_active = false
	_smart_tip_body_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_smart_tip_body_rtl.visible = false
	_smart_tip_body_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if norm_f != null:
		_smart_tip_body_rtl.add_theme_font_override("normal_font", norm_f)
	if bold_f != null:
		_smart_tip_body_rtl.add_theme_font_override("bold_font", bold_f)
	_smart_tip_body_rtl.add_theme_font_size_override("normal_font_size", 13)
	_smart_tip_body_rtl.add_theme_font_size_override("bold_font_size", 13)
	_smart_tip_body_rtl.add_theme_constant_override("line_separation", 3)
	_smart_tip_body_rtl.add_theme_color_override("default_color", Color("#f2e9d8"))
	vb.add_child(_smart_tip_body_rtl)

	# Precision golden pointer caret pointing directly at hovered icon center
	_smart_tooltip_arrow = _SmartTooltipCaret.new()
	_smart_tooltip_arrow.name = "SmartTooltipCaret"
	_smart_tooltip_arrow.visible = false
	_smart_tooltip_arrow.custom_minimum_size = Vector2(14.0, 8.0)
	_smart_tooltip_arrow.size = Vector2(14.0, 8.0)
	_smart_tooltip_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smart_tip_host.add_child(_smart_tooltip_arrow)


func _bind_smart_tooltip(ctrl: Control, payload: Variant) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	ctrl.tooltip_text = ""
	if payload is Dictionary:
		ctrl.set_meta("smart_tip", (payload as Dictionary).duplicate(true))
		ctrl.remove_meta("smart_tip_raw")
	else:
		var raw_s: String = str(payload).strip_edges()
		if raw_s.is_empty():
			ctrl.remove_meta("smart_tip")
			ctrl.remove_meta("smart_tip_raw")
			if _smart_tip_owner == ctrl:
				_hide_smart_tooltip()
			return
		ctrl.set_meta("smart_tip_raw", raw_s)
		ctrl.remove_meta("smart_tip")

	if not bool(ctrl.get_meta("_smart_tip_bound", false)):
		ctrl.set_meta("_smart_tip_bound", true)
		var cap_ctrl: Control = ctrl
		ctrl.mouse_entered.connect(func() -> void:
			_show_smart_tooltip_for(cap_ctrl)
		)
		ctrl.mouse_exited.connect(func() -> void:
			if _smart_tip_owner == cap_ctrl:
				_hide_smart_tooltip()
		)
		ctrl.hidden.connect(func() -> void:
			if _smart_tip_owner == cap_ctrl:
				_hide_smart_tooltip()
		)
		ctrl.tree_exiting.connect(func() -> void:
			if _smart_tip_owner == cap_ctrl:
				_hide_smart_tooltip()
		)
		if ctrl is BaseButton:
			(ctrl as BaseButton).button_down.connect(func() -> void:
				if _smart_tip_owner == cap_ctrl:
					_hide_smart_tooltip()
			)

	# If player is ALREADY hovering this control, refresh content smoothly in-place!
	if _smart_tip_owner == ctrl and _smart_tooltip_panel != null and _smart_tooltip_panel.visible:
		_show_smart_tooltip_for(ctrl)


func _install_smart_tooltip_interceptor() -> void:
	if _root != null:
		_attach_smart_tooltip_recursive(_root)
	if _karma_modal != null:
		_attach_smart_tooltip_recursive(_karma_modal)
	var tree := get_tree()
	if tree != null and not _smart_tip_node_added_bound:
		if not tree.node_added.is_connected(_on_tree_node_added_tooltip_check):
			tree.node_added.connect(_on_tree_node_added_tooltip_check)
		_smart_tip_node_added_bound = true


func _attach_smart_tooltip_recursive(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node == _smart_tip_host:
		return
	if node is Control:
		var c := node as Control
		if not c.tooltip_text.is_empty():
			var raw_t: String = c.tooltip_text
			c.tooltip_text = ""
			_bind_smart_tooltip(c, raw_t)
		elif c.has_meta("smart_tip") and not bool(c.get_meta("_smart_tip_bound", false)):
			_bind_smart_tooltip(c, c.get_meta("smart_tip"))
	for ch in node.get_children():
		_attach_smart_tooltip_recursive(ch)


func _on_tree_node_added_tooltip_check(node: Node) -> void:
	if node == null or not (node is Control):
		return
	if not is_ancestor_of(node):
		return
	if _smart_tip_host != null and (node == _smart_tip_host or _smart_tip_host.is_ancestor_of(node)):
		return
	call_deferred("_check_added_tooltip_node", node)


func _check_added_tooltip_node(node: Node) -> void:
	if node == null or not is_instance_valid(node) or not (node is Control):
		return
	var c := node as Control
	if not c.tooltip_text.is_empty():
		var raw_t: String = c.tooltip_text
		c.tooltip_text = ""
		_bind_smart_tooltip(c, raw_t)
	elif c.has_meta("smart_tip") and not bool(c.get_meta("_smart_tip_bound", false)):
		_bind_smart_tooltip(c, c.get_meta("smart_tip"))


func _poll_smart_tooltip_guard() -> void:
	if _smart_tooltip_panel == null:
		return
	if not _hud_visible or (_settings_modal != null and _settings_modal.visible) or (_victory_overlay != null and _victory_overlay.visible):
		if _smart_tooltip_panel.visible:
			_hide_smart_tooltip()
		return
	var vp := get_viewport()
	if vp == null:
		return
	var hov := vp.gui_get_hovered_control()
	if hov != null and is_instance_valid(hov) and is_ancestor_of(hov):
		# Walk up to find nearest control carrying tooltip_text or smart_tip
		var cur: Control = hov
		while cur != null and cur != _root and cur != self:
			if not cur.tooltip_text.is_empty():
				var late_raw: String = cur.tooltip_text
				cur.tooltip_text = ""
				_bind_smart_tooltip(cur, late_raw)
				_show_smart_tooltip_for(cur)
				return
			if cur.has_meta("smart_tip") or cur.has_meta("smart_tip_raw"):
				if _smart_tip_owner != cur or not _smart_tooltip_panel.visible:
					_show_smart_tooltip_for(cur)
				return
			var par := cur.get_parent()
			cur = par as Control if par is Control else null

	if _smart_tooltip_panel.visible:
		if _smart_tip_owner == null or not is_instance_valid(_smart_tip_owner) or not _smart_tip_owner.is_visible_in_tree():
			_hide_smart_tooltip()
			return
		var mp := vp.get_mouse_position()
		if not _smart_tip_owner.get_global_rect().grow(3.0).has_point(mp):
			_hide_smart_tooltip()


func _show_smart_tooltip_for(ctrl: Control) -> void:
	if _smart_tooltip_panel == null or ctrl == null or not is_instance_valid(ctrl):
		return
	if not _hud_visible or not ctrl.is_visible_in_tree():
		return
	if (_settings_modal != null and _settings_modal.visible) or (_victory_overlay != null and _victory_overlay.visible):
		return

	var payload: Dictionary = {}
	if ctrl.has_meta("smart_tip"):
		var pv: Variant = ctrl.get_meta("smart_tip")
		if pv is Dictionary:
			payload = pv as Dictionary
	elif ctrl.has_meta("smart_tip_raw"):
		payload = _parse_raw_tooltip_to_payload(str(ctrl.get_meta("smart_tip_raw")))
	elif not ctrl.tooltip_text.is_empty():
		var raw_t: String = ctrl.tooltip_text
		ctrl.tooltip_text = ""
		ctrl.set_meta("smart_tip_raw", raw_t)
		payload = _parse_raw_tooltip_to_payload(raw_t)

	if payload.is_empty():
		return

	var was_same_visible: bool = (_smart_tip_owner == ctrl and _smart_tooltip_panel.visible)
	var sig: String = "%d|%s|%s|%s|%s|%s" % [
		ctrl.get_instance_id(),
		str(payload.get("title", "")),
		str(payload.get("status", "")),
		str(payload.get("body", "")),
		str(payload.get("mana", "")),
		str(payload.get("cd", "")),
	]
	_smart_tip_owner = ctrl

	if not was_same_visible or sig != _smart_tip_last_sig:
		_smart_tip_last_sig = sig
		_render_smart_tooltip_content(payload)
		_smart_tooltip_panel.visible = true
		_smart_tooltip_arrow.visible = true
		_position_smart_tooltip(ctrl, not was_same_visible)
		call_deferred("_position_smart_tooltip", ctrl, false)


func _hide_smart_tooltip() -> void:
	_smart_tip_owner = null
	_smart_tip_last_sig = ""
	if _smart_tip_tween != null and _smart_tip_tween.is_valid():
		_smart_tip_tween.kill()
	if _smart_tooltip_panel != null:
		_smart_tooltip_panel.visible = false
	if _smart_tooltip_arrow != null:
		_smart_tooltip_arrow.visible = false


func _position_smart_tooltip(ctrl: Control, animate: bool) -> void:
	if _smart_tooltip_panel == null or _smart_tooltip_arrow == null:
		return
	if not _smart_tooltip_panel.visible or ctrl == null or not is_instance_valid(ctrl) or ctrl != _smart_tip_owner:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vp_sz: Vector2 = vp.get_visible_rect().size
	var rect: Rect2 = ctrl.get_global_rect()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return

	_smart_tooltip_panel.reset_size()
	var tip_sz: Vector2 = _smart_tooltip_panel.get_combined_minimum_size()
	tip_sz.x = clampf(tip_sz.x, _smart_tooltip_panel.custom_minimum_size.x, 336.0)
	_smart_tooltip_panel.size = tip_sz

	var anchor_cx: float = rect.position.x + rect.size.x * 0.5
	var px: float = clampf(anchor_cx - tip_sz.x * 0.5, 12.0, maxf(12.0, vp_sz.x - tip_sz.x - 12.0))
	var py: float = rect.position.y - tip_sz.y - 10.0
	var placed_below: bool = false
	if py < 12.0:
		placed_below = true
		py = clampf(rect.end.y + 10.0, 12.0, maxf(12.0, vp_sz.y - tip_sz.y - 12.0))

	_smart_tooltip_panel.position = Vector2(px, py)

	var arrow_w: float = 14.0
	var arrow_h: float = 8.0
	var arrow_x: float = clampf(anchor_cx - arrow_w * 0.5, px + 14.0, px + tip_sz.x - arrow_w - 14.0)
	var arrow_y: float = (py - arrow_h + 1.5) if placed_below else (py + tip_sz.y - 1.5)
	_smart_tooltip_arrow.pointing_down = not placed_below
	_smart_tooltip_arrow.border_col = _smart_tooltip_panel_sb.border_color
	_smart_tooltip_arrow.position = Vector2(arrow_x, arrow_y)
	_smart_tooltip_arrow.queue_redraw()

	if animate:
		if _smart_tip_tween != null and _smart_tip_tween.is_valid():
			_smart_tip_tween.kill()
		var dy: float = -4.0 if placed_below else 4.0
		_smart_tooltip_panel.modulate.a = 0.0
		_smart_tooltip_arrow.modulate.a = 0.0
		_smart_tooltip_panel.position.y = py + dy
		_smart_tooltip_arrow.position.y = arrow_y + dy
		_smart_tip_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_smart_tip_tween.tween_property(_smart_tooltip_panel, "modulate:a", 1.0, 0.10)
		_smart_tip_tween.tween_property(_smart_tooltip_arrow, "modulate:a", 1.0, 0.10)
		_smart_tip_tween.tween_property(_smart_tooltip_panel, "position:y", py, 0.10)
		_smart_tip_tween.tween_property(_smart_tooltip_arrow, "position:y", arrow_y, 0.10)
	else:
		if _smart_tip_tween == null or not _smart_tip_tween.is_valid() or not _smart_tip_tween.is_running():
			_smart_tooltip_panel.modulate.a = 1.0
			_smart_tooltip_arrow.modulate.a = 1.0


func _render_smart_tooltip_content(payload: Dictionary) -> void:
	var title_txt: String = Loc.translate_text(str(payload.get("title", "")).strip_edges())
	var kanji_txt: String = str(payload.get("kanji", "")).strip_edges()
	var hk_txt: String = str(payload.get("hotkey", "")).strip_edges()
	var sub_txt: String = Loc.translate_text(str(payload.get("subtitle", "")).strip_edges())
	var body_txt: String = Loc.translate_text(str(payload.get("body", "")).strip_edges())
	var status_txt: String = Loc.translate_text(str(payload.get("status", "")).strip_edges())
	var icon_name: String = str(payload.get("icon", "")).strip_edges()
	var is_ult: bool = bool(payload.get("is_ultimate", false))

	var has_rich_content: bool = (
		not body_txt.is_empty()
		or not status_txt.is_empty()
		or payload.has("mana")
		or payload.has("spirit")
		or payload.has("cd")
		or payload.has("costs")
		or not str(payload.get("meta_line", "")).strip_edges().is_empty()
	)
	var content_w: float = 310.0 if has_rich_content else clampf(float(title_txt.length() + kanji_txt.length()) * 8.4 + (42.0 if not hk_txt.is_empty() else 12.0), 176.0, 310.0)
	_smart_tooltip_panel.custom_minimum_size = Vector2(content_w + 24.0, 0.0)
	_smart_tip_title_rtl.custom_minimum_size = Vector2(maxf(120.0, content_w - (46.0 if not hk_txt.is_empty() else 0.0)), 0.0)
	_smart_tip_meta_rtl.custom_minimum_size = Vector2(content_w, 0.0)
	_smart_tip_body_rtl.custom_minimum_size = Vector2(content_w, 0.0)
	_smart_tip_status_lbl.custom_minimum_size = Vector2(content_w, 0.0)

	_smart_tooltip_panel_sb.border_color = Color(0.96, 0.42, 0.34, 0.94) if is_ult else COL_GOLD_LINE

	# 1. Title + optional inline glyph + Kanji in muted vermilion + optional subtitle
	_smart_tip_title_rtl.clear()
	if not icon_name.is_empty():
		var ttex := _load_ui_glyph(icon_name)
		if ttex != null:
			_smart_tip_title_rtl.add_image(ttex, 16, 16, Color.WHITE, INLINE_ALIGNMENT_CENTER)
			_smart_tip_title_rtl.append_text(" ")
	_smart_tip_title_rtl.append_text("[b][color=#f6d97e]%s[/color][/b]" % _escape_bbcode(title_txt))
	if not kanji_txt.is_empty():
		_smart_tip_title_rtl.append_text("  [color=#d86b58]%s[/color]" % _escape_bbcode(kanji_txt))
	if not sub_txt.is_empty():
		_smart_tip_title_rtl.append_text("  [color=#b4a792](%s)[/color]" % _escape_bbcode(sub_txt))

	# Hotkey Pill
	if not hk_txt.is_empty():
		_smart_tip_hk_panel.visible = true
		_smart_tip_hk_lbl.text = hk_txt
	else:
		_smart_tip_hk_panel.visible = false

	# 2. Meta / Cost Strip
	var has_meta: bool = _append_rich_meta_strip(_smart_tip_meta_rtl, payload)
	_smart_tip_meta_rtl.visible = has_meta

	# 3. Optional Status / Lock Line
	var has_status: bool = not status_txt.is_empty()
	_smart_tip_status_lbl.visible = has_status
	if has_status:
		_smart_tip_status_lbl.text = status_txt
		var st_col_v: Variant = payload.get("status_col", COL_GOLD_BRIGHT)
		_smart_tip_status_lbl.add_theme_color_override("font_color", st_col_v as Color if st_col_v is Color else COL_GOLD_BRIGHT)

	# 4. Enriched Body Description
	var has_body: bool = not body_txt.is_empty()
	_smart_tip_body_rtl.visible = has_body
	if has_body:
		_append_enriched_body(_smart_tip_body_rtl, body_txt)

	_smart_tip_divider.visible = has_meta or has_status or has_body


func _parse_raw_tooltip_to_payload(raw_text: String) -> Dictionary:
	var txt: String = raw_text.strip_edges()
	if txt.is_empty():
		return {}

	var lines: PackedStringArray = txt.split("\n", false)
	var first_line: String = lines[0].strip_edges()
	var hk: String = ""

	# Extract trailing [Hotkey] badge (e.g., [2], [F4], [Esc], [.])
	var lb: int = first_line.rfind("[")
	var rb: int = first_line.rfind("]")
	if lb >= 0 and rb > lb and rb >= first_line.length() - 2:
		var cand_hk: String = first_line.substr(lb + 1, rb - lb - 1).strip_edges()
		if cand_hk.length() >= 1 and cand_hk.length() <= 6:
			hk = cand_hk
			first_line = (first_line.substr(0, lb) + first_line.substr(rb + 1)).strip_edges()

	# Split kanji if present after " · " (e.g. "Пламя Кансая · 龍炎球")
	var title: String = first_line
	var kanji: String = ""
	var meta_parts: PackedStringArray = PackedStringArray()
	var body_lines: PackedStringArray = PackedStringArray()

	if first_line.contains(" · "):
		var segs := first_line.split(" · ", false)
		var kept_title := PackedStringArray()
		for seg in segs:
			var s_clean: String = seg.strip_edges()
			if _contains_cjk(s_clean):
				kanji = s_clean
			elif s_clean.contains("Духа") or s_clean.contains("КД") or s_clean.contains("Мана"):
				meta_parts.append(s_clean)
			else:
				kept_title.append(s_clean)
		if not kept_title.is_empty():
			title = " · ".join(kept_title)

	for i in range(1, lines.size()):
		var ln: String = lines[i].strip_edges()
		if ln.is_empty():
			continue
		var lo: String = ln.to_lower()
		if lo.begins_with("мана:") or lo.begins_with("стоимость:") or lo.begins_with("перезарядка:") or lo.begins_with("пинг:"):
			meta_parts.append(ln)
		else:
			body_lines.append(ln)

	var out: Dictionary = { "title": title }
	if not kanji.is_empty():
		out["kanji"] = kanji
	if not hk.is_empty():
		out["hotkey"] = hk
	if not meta_parts.is_empty():
		out["meta_line"] = " | ".join(meta_parts)
	if not body_lines.is_empty():
		out["body"] = "\n".join(body_lines)
	return out


func _append_rich_meta_strip(rtl: RichTextLabel, payload: Dictionary) -> bool:
	rtl.clear()
	var wrote_any: bool = false

	var append_chip := func(glyph: String, label_bb: String) -> void:
		if wrote_any:
			rtl.append_text("   ")
		var tex := _load_ui_glyph(glyph)
		if tex != null:
			rtl.add_image(tex, 15, 15, Color.WHITE, INLINE_ALIGNMENT_CENTER)
			rtl.append_text(" ")
		rtl.append_text(label_bb)
		wrote_any = true

	if payload.has("mana"):
		var mv: int = int(payload.get("mana", 0))
		append_chip.call("ic_mana.png", "[color=#62c8ff]%s[/color]" % (Loc.t("Без маны", "No Mana") if mv <= 0 else (Loc.t("Мана %d", "Mana %d") % mv)))

	if payload.has("spirit"):
		var sv: int = int(payload.get("spirit", 0))
		append_chip.call("ic_spirit.png", "[color=#65e8de]%s[/color]" % (Loc.t("%d Духа", "%d Spirit") % sv))

	if payload.has("cd"):
		var cdv: int = int(payload.get("cd", 0))
		if cdv > 0:
			var cd_str: String = (Loc.t("%d мин", "%d min") % (cdv / 60)) if (cdv >= 120 and cdv % 60 == 0) else (Loc.t("%d сек", "%d s") % cdv)
			append_chip.call("ic_cd.png", "[color=#f2cf78]%s[/color]" % cd_str)

	if payload.has("costs"):
		var cv: Variant = payload.get("costs")
		if cv is Dictionary:
			var cd: Dictionary = cv as Dictionary
			var w: int = int(cd.get("wood", 0))
			var f: int = int(cd.get("food", 0))
			var g: int = int(cd.get("gold", 0))
			var s: int = int(cd.get("stone", 0))
			if w > 0:
				append_chip.call("ic_wood.png", "[color=#e8bb84]%d[/color]" % w)
			if f > 0:
				append_chip.call("ic_food.png", "[color=#f2f4e2]%d[/color]" % f)
			if g > 0:
				append_chip.call("ic_gold.png", "[color=#ffe259]%d[/color]" % g)
			if s > 0:
				append_chip.call("ic_stone.png", "[color=#bdd0e4]%d[/color]" % s)
			if w <= 0 and f <= 0 and g <= 0 and s <= 0 and not wrote_any:
				rtl.append_text("[color=#99e8b8]%s[/color]" % Loc.t("Без затрат", "Free"))
				wrote_any = true

	if payload.has("pop"):
		var pop_c: int = int(payload.get("pop", 0))
		if pop_c > 0:
			append_chip.call("ic_hp.png", "[color=#b8e8c6]%s[/color]" % (Loc.t("Население %d", "Pop %d") % pop_c))

	var meta_line: String = Loc.translate_text(str(payload.get("meta_line", "")).strip_edges())
	if not meta_line.is_empty():
		var cleaned: String = meta_line.replace("Стоимость:", "").replace("Cost:", "").strip_edges()
		var chunks: PackedStringArray = cleaned.replace(" | ", " · ").split(" · ", false)
		for raw_c in chunks:
			var c: String = raw_c.strip_edges()
			if c.is_empty():
				continue
			var lo: String = c.to_lower()
			if lo.contains("мана"):
				append_chip.call("ic_mana.png", "[color=#62c8ff]%s[/color]" % _escape_bbcode(c))
			elif lo.contains("перезаряд") or lo.contains("кд"):
				append_chip.call("ic_cd.png", "[color=#f2cf78]%s[/color]" % _escape_bbcode(c))
			elif lo.contains("дух"):
				append_chip.call("ic_spirit.png", "[color=#65e8de]%s[/color]" % _escape_bbcode(c))
			elif lo.contains("дерев"):
				append_chip.call("ic_wood.png", "[color=#e8bb84]%s[/color]" % _escape_bbcode(c))
			elif lo.contains("рис") or lo.contains("пищ"):
				append_chip.call("ic_food.png", "[color=#f2f4e2]%s[/color]" % _escape_bbcode(c))
			elif lo.contains("золот"):
				append_chip.call("ic_gold.png", "[color=#ffe259]%s[/color]" % _escape_bbcode(c))
			elif lo.contains("кам"):
				append_chip.call("ic_stone.png", "[color=#bdd0e4]%s[/color]" % _escape_bbcode(c))
			else:
				if wrote_any:
					rtl.append_text("  ·  ")
				rtl.append_text("[color=#d8ceba]%s[/color]" % _escape_bbcode(c))
				wrote_any = true

	return wrote_any


func _append_enriched_body(rtl: RichTextLabel, body_text: String) -> void:
	rtl.clear()
	var lines: PackedStringArray = body_text.split("\n", false)
	var icon_rules: Array[Dictionary] = [
		{ "key": "range", "glyph": "ic_range.png", "col": "#f5ba66", "stems": ["дальност"] },
		{ "key": "aoe",   "glyph": "ic_aoe.png",   "col": "#f2cf78", "stems": ["област", "радиус", "зоне пораж"] },
		{ "key": "fire",  "glyph": "ic_fire.png",  "col": "#ff8562", "stems": ["поджиг", "огненн", "огонь", "лав", "сжиг", "обжиг", "пламен"] },
		{ "key": "dmg",   "glyph": "ic_dmg.png",   "col": "#f8b974", "stems": ["урон", "атакуя", "атаки"] },
		{ "key": "hp",    "glyph": "ic_hp.png",    "col": "#6ee8a2", "stems": ["исцел", "лечит", "восстанавлив", "реген", "hp"] },
		{ "key": "armor", "glyph": "ic_armor.png", "col": "#9bc8ee", "stems": ["брон", "неуязвим", "щит"] },
		{ "key": "speed", "glyph": "ic_speed.png", "col": "#6ee8dc", "stems": ["скорост", "ускоря", "полёт"] },
		{ "key": "gold",  "glyph": "ic_gold.png",  "col": "#ffe259", "stems": ["золота", "золото"] },
		{ "key": "spirit","glyph": "ic_spirit.png","col": "#65e8de", "stems": ["духа", "дух ками"] },
		{ "key": "cd",    "glyph": "ic_cd.png",    "col": "#f2cf78", "stems": ["перезарядк", "откат"] },
	]
	var used_icons: Dictionary = {}

	for li in range(lines.size()):
		if li > 0:
			rtl.append_text("\n")
		var words: PackedStringArray = lines[li].split(" ", false)
		for wi in range(words.size()):
			if wi > 0:
				rtl.append_text(" ")
			var w: String = words[wi]
			var w_lo: String = w.to_lower()
			var matched_rule: Dictionary = {}
			for rule in icon_rules:
				var rkey: String = str(rule["key"])
				if used_icons.has(rkey):
					continue
				var stems: Array = rule["stems"]
				for st in stems:
					if w_lo.contains(str(st)):
						matched_rule = rule
						used_icons[rkey] = true
						break
				if not matched_rule.is_empty():
					break

			if not matched_rule.is_empty():
				var itex := _load_ui_glyph(str(matched_rule["glyph"]))
				if itex != null:
					rtl.add_image(itex, 14, 14, Color.WHITE, INLINE_ALIGNMENT_CENTER)
					rtl.append_text(" ")
				rtl.append_text("[b][color=%s]%s[/color][/b]" % [str(matched_rule["col"]), _escape_bbcode(w)])
			elif _is_numeric_stat_token(w):
				rtl.append_text("[b][color=#f6d97e]%s[/color][/b]" % _escape_bbcode(w))
			else:
				rtl.append_text("[color=#f2e9d8]%s[/color]" % _escape_bbcode(w))


func _is_numeric_stat_token(word: String) -> bool:
	var stripped: String = word.strip_edges().trim_prefix("(").trim_suffix(")").trim_suffix(",").trim_suffix(".").trim_suffix(":").trim_suffix(";")
	if stripped.is_empty():
		return false
	var has_digit: bool = false
	for i in range(stripped.length()):
		var ch: int = stripped.unicode_at(i)
		if ch >= 48 and ch <= 57:
			has_digit = true
			break
	if not has_digit:
		return false
	return stripped.begins_with("+") or stripped.begins_with("-") or stripped.begins_with("−") or stripped.ends_with("%") or stripped.ends_with("м") or stripped.ends_with("с") or stripped.contains("/")


func _contains_cjk(s: String) -> bool:
	for i in range(s.length()):
		var code: int = s.unicode_at(i)
		if (code >= 0x3040 and code <= 0x30FF) or (code >= 0x4E00 and code <= 0x9FFF):
			return true
	return false


func _escape_bbcode(s: String) -> String:
	return s.replace("[", "[lb]")


func _count_local_heroes_total() -> int:
	if world == null:
		return 0
	var snap: Dictionary = world.latest_snapshot
	var u_teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var u_kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var n: int = mini(u_teams.size(), u_kinds.size())
	var cnt: int = 0
	var lt: int = world.local_team
	for i in range(n):
		if u_teams[i] == lt:
			var k: int = u_kinds[i]
			if k == 15 or k == 16 or k == 17 or k == 30 or k == 31:
				cnt += 1
	if world.sim_bridge != null and not _is_net_client() and world.sim_bridge.has_method("GetBuildingCommandInfo"):
		var b_ids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
		var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
		var b_kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
		var bn: int = mini(b_ids.size(), mini(b_teams.size(), b_kinds.size()))
		for bi in range(bn):
			if b_teams[bi] == lt and b_kinds[bi] == 16:
				var qi_v: Variant = world.sim_bridge.call("GetBuildingCommandInfo", b_ids[bi])
				if qi_v is Dictionary:
					cnt += int((qi_v as Dictionary).get("queue_count", 0))
	return cnt


func _has_local_hero_kind(ukey: String) -> bool:
	if world == null or ukey.is_empty():
		return false
	var target_kind: int = -1
	match ukey.to_lower():
		"hero_onijutsu":
			target_kind = 15
		"hero_dzumamoto":
			target_kind = 16
		"hero_shiro":
			target_kind = 17
		"hero_tanzen":
			target_kind = 30
		"hero_yukihime":
			target_kind = 31
		_:
			return false
	var snap: Dictionary = world.latest_snapshot
	var u_teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var u_kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var n: int = mini(u_teams.size(), u_kinds.size())
	var lt: int = world.local_team
	for i in range(n):
		if u_teams[i] == lt and u_kinds[i] == target_kind:
			return true
	if world.sim_bridge != null and not _is_net_client() and world.sim_bridge.has_method("GetBuildingCommandInfo"):
		var b_ids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
		var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
		var b_kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
		var bn: int = mini(b_ids.size(), mini(b_teams.size(), b_kinds.size()))
		for bi in range(bn):
			if b_teams[bi] == lt and b_kinds[bi] == 16:
				var qi_v: Variant = world.sim_bridge.call("GetBuildingCommandInfo", b_ids[bi])
				if qi_v is Dictionary:
					var qd: Dictionary = qi_v as Dictionary
					var q_keys: Array = qd.get("queue_unit_keys", [])
					for qk in q_keys:
						if str(qk).to_lower() == ukey.to_lower():
							return true
					if str(qd.get("training_unit_key", "")).to_lower() == ukey.to_lower():
						return true
	return false


func _get_players_info_list(hud_st: Dictionary, snap: Dictionary) -> Array:
	var pi_v: Variant = hud_st.get("players_info", snap.get("players", []))
	if pi_v is Array:
		return pi_v as Array
	return []


func _get_local_allied_mask(hud_st: Dictionary, snap: Dictionary, lp: Dictionary) -> int:
	var lt: int = world.local_team if world != null else 0
	var m: int = int(hud_st.get("local_allied_mask", snap.get("local_allied_mask", lp.get("allied_mask", 1 << lt))))
	return m


func _update_market_tribute_ui_live(lp: Dictionary) -> void:
	if _market_tribute_box == null or not is_instance_valid(_market_tribute_box) or world == null:
		return
	var hud_st: Dictionary = _fetch_hud_state()
	var snap: Dictionary = world.latest_snapshot
	var p_arr: Array = _get_players_info_list(hud_st, snap)
	var lt: int = world.local_team
	var allied_mask: int = _get_local_allied_mask(hud_st, snap, lp)
	var allies: Array[Dictionary] = []
	var sig_parts: Array[String] = []
	for pv in p_arr:
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var pt: int = int(pd.get("team", -1))
		if pt < 0 or pt == lt:
			continue
		if bool(pd.get("defeated", false)):
			continue
		if (allied_mask & (1 << pt)) == 0:
			continue
		var hm: bool = bool(pd.get("has_market", false))
		var nm: String = str(pd.get("name", "Клан %d" % (pt + 1)))
		allies.append({"team": pt, "name": nm, "has_market": hm, "color_hex": str(pd.get("color_hex", "#55aaff"))})
		sig_parts.append("%d:%d:%s" % [pt, 1 if hm else 0, nm])

	var sig: String = "|".join(sig_parts)
	if allies.is_empty():
		_market_tribute_box.visible = false
		_market_tribute_sig = ""
		return
	_market_tribute_box.visible = true
	if _market_tribute_sig == sig:
		return
	_market_tribute_sig = sig

	for c in _market_tribute_box.get_children():
		c.queue_free()

	var hdr := Label.new()
	hdr.text = "ОТПРАВКА РЕСУРСОВ СОЮЗНИКАМ · 貢  (клик: 100 · Shift: 500)"
	JapaneseUiTheme.style_ui_bold_label(hdr, 10, COL_GOLD_BRIGHT)
	_market_tribute_box.add_child(hdr)

	var res_defs := [
		{"k": "food", "lbl": "Рис"},
		{"k": "wood", "lbl": "Дерево"},
		{"k": "gold", "lbl": "Золото"},
		{"k": "stone", "lbl": "Камень"},
	]
	for al in allies:
		var ally_t: int = int(al["team"])
		var has_mkt: bool = bool(al["has_market"])
		var row_p := PanelContainer.new()
		row_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_p.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.085, 0.115, 0.165, 0.94), Color(0.28, 0.68, 0.96, 0.65), 6, 1, 8, 4))
		_market_tribute_box.add_child(row_p)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row_p.add_child(row)

		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(8.0, 20.0)
		dot.color = Color.html(str(al["color_hex"]))
		row.add_child(dot)

		var nm_lbl := Label.new()
		nm_lbl.text = str(al["name"])
		nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		JapaneseUiTheme.style_ui_bold_label(nm_lbl, 11, Color(0.76, 0.92, 1.0))
		row.add_child(nm_lbl)

		if not has_mkt:
			var lock_lbl := Label.new()
			lock_lbl.text = "У союзника нет Рынка"
			JapaneseUiTheme.style_ui_bold_label(lock_lbl, 11, Color(0.96, 0.56, 0.44))
			row.add_child(lock_lbl)

		for rd in res_defs:
			var rk: String = str(rd["k"])
			var btn := _make_compact_btn(str(rd["lbl"]), "", Vector2(60.0, 24.0), Color(0.14, 0.22, 0.30, 0.95), 10, false, false)
			btn.disabled = not has_mkt
			btn.tooltip_text = ("Отправить 100 %s союзнику (Shift+клик: 500)" % str(rd["lbl"])) if has_mkt else "Союзник должен построить Рынок для получения ресурсов"
			var cap_t: int = ally_t
			var cap_rk: String = rk
			btn.pressed.connect(func() -> void:
				var amt: int = 500 if Input.is_key_pressed(KEY_SHIFT) else 100
				_cmd_send_tribute(cap_t, cap_rk, amt)
				_play_click()
			)
			row.add_child(btn)


func _build_diplomacy_ui() -> void:
	if _root == null:
		return

	# 1. Top-Right Diplomacy Strip (visible only in Diplomacy Mode)
	_dip_top_bar = HBoxContainer.new()
	_dip_top_bar.name = "DiplomacyTopBar"
	_dip_top_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_dip_top_bar.offset_right = -192.0 if _is_training_mode() else -12.0
	_dip_top_bar.offset_left = _dip_top_bar.offset_right - 330.0
	_dip_top_bar.offset_top = 72.0
	_dip_top_bar.offset_bottom = 108.0
	_dip_top_bar.alignment = BoxContainer.ALIGNMENT_END
	_dip_top_bar.add_theme_constant_override("separation", 6)
	_dip_top_bar.visible = false
	_root.add_child(_dip_top_bar)

	_dip_panel_btn = _make_compact_btn("Дипломатия · 外交", "", Vector2(158.0, 34.0), Color(0.11, 0.16, 0.24, 0.95), 12, false, true)
	_dip_panel_btn.pressed.connect(func() -> void:
		if _dip_panel != null:
			_dip_panel.visible = not _dip_panel.visible
			_dip_panel_sig = ""
			_play_click()
	)
	_dip_top_bar.add_child(_dip_panel_btn)

	_dip_break_top_btn = _make_compact_btn("Разорвать союз", "", Vector2(148.0, 34.0), Color(0.46, 0.10, 0.10, 0.96), 12, false, true)
	_dip_break_top_btn.visible = false
	_dip_break_top_btn.tooltip_text = "Мгновенно разорвать партнёрство (появится окно подтверждения)"
	_dip_break_top_btn.pressed.connect(func() -> void:
		_open_diplomacy_break_modal(-1)
		_play_click()
	)
	_dip_top_bar.add_child(_dip_break_top_btn)

	# 2. Live Diplomacy Roster Drawer
	_dip_panel = PanelContainer.new()
	_dip_panel.name = "DiplomacyRosterPanel"
	_dip_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_dip_panel.offset_right = _dip_top_bar.offset_right
	_dip_panel.offset_left = _dip_top_bar.offset_right - 390.0
	_dip_panel.offset_top = 114.0
	_dip_panel.offset_bottom = 420.0
	_dip_panel.visible = false
	_dip_panel.add_theme_stylebox_override("panel", JapaneseUiTheme.make_urushi_panel(12, 12, Color(1.0, 1.0, 1.0, 0.97)))
	_root.add_child(_dip_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	_dip_panel.add_child(pv)

	var phdr := HBoxContainer.new()
	pv.add_child(phdr)
	var plbl := Label.new()
	plbl.text = "ДИПЛОМАТИЯ КЛАНОВ · 外交"
	plbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_display_label(plbl, 15, COL_GOLD_BRIGHT, false)
	phdr.add_child(plbl)
	var pcls := _make_compact_btn("✕", "", Vector2(28.0, 26.0), COL_LACQUER_CARD, 12, false, false)
	pcls.pressed.connect(func() -> void: _dip_panel.visible = false)
	phdr.add_child(pcls)

	var p_sc := ScrollContainer.new()
	p_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(p_sc)
	_dip_panel_list = VBoxContainer.new()
	_dip_panel_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dip_panel_list.add_theme_constant_override("separation", 5)
	p_sc.add_child(_dip_panel_list)

	# 3. Incoming Proposal Banner
	_dip_offer_bar = PanelContainer.new()
	_dip_offer_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_dip_offer_bar.anchor_left = 0.5
	_dip_offer_bar.anchor_right = 0.5
	_dip_offer_bar.offset_left = -250.0
	_dip_offer_bar.offset_right = 250.0
	_dip_offer_bar.offset_top = 80.0
	_dip_offer_bar.offset_bottom = 128.0
	_dip_offer_bar.visible = false
	_dip_offer_bar.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.08, 0.14, 0.22, 0.96), Color(0.28, 0.78, 1.0, 0.92), 10, 2, 12, 8))
	_root.add_child(_dip_offer_bar)

	var oh := HBoxContainer.new()
	oh.add_theme_constant_override("separation", 8)
	_dip_offer_bar.add_child(oh)
	_dip_offer_lbl = Label.new()
	_dip_offer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	JapaneseUiTheme.style_ui_bold_label(_dip_offer_lbl, 13, Color(0.84, 0.95, 1.0))
	oh.add_child(_dip_offer_lbl)
	var o_acc := _make_compact_btn("Принять", "", Vector2(88.0, 28.0), Color(0.14, 0.42, 0.24, 0.96), 12, false, false)
	o_acc.pressed.connect(func() -> void:
		if _dip_offer_from >= 0:
			_cmd_dip_respond(_dip_offer_from, true)
			_dip_offer_bar.visible = false
			_play_click()
	)
	oh.add_child(o_acc)
	var o_dec := _make_compact_btn("Отклонить", "", Vector2(92.0, 28.0), Color(0.38, 0.14, 0.14, 0.96), 12, false, false)
	o_dec.pressed.connect(func() -> void:
		if _dip_offer_from >= 0:
			_cmd_dip_respond(_dip_offer_from, false)
			_dip_offer_bar.visible = false
			_play_click()
	)
	oh.add_child(o_dec)

	# 4. Start-of-Match Diplomacy Council Modal
	_dip_council_modal = PanelContainer.new()
	_dip_council_modal.set_anchors_preset(Control.PRESET_CENTER)
	_dip_council_modal.offset_left = -250.0
	_dip_council_modal.offset_right = 250.0
	_dip_council_modal.offset_top = -200.0
	_dip_council_modal.offset_bottom = 200.0
	_dip_council_modal.visible = false
	_dip_council_modal.add_theme_stylebox_override("panel", JapaneseUiTheme.make_washi_scroll(20, 18, Color.WHITE))
	_root.add_child(_dip_council_modal)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	_dip_council_modal.add_child(cv)
	var c_title := Label.new()
	c_title.text = "Совет Дипломатии · 外交"
	JapaneseUiTheme.style_display_label(c_title, 22, JapaneseUiTheme.COL_CRIMSON_INK, false)
	cv.add_child(c_title)
	var c_sub := Label.new()
	c_sub.text = "Все кланы начинают врагами. Выберите тех, кому хотите сразу предложить партнёрство, или начните в одиночку."
	c_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(c_sub, 13, JapaneseUiTheme.COL_SUMI_INK, false)
	cv.add_child(c_sub)
	_dip_council_list = VBoxContainer.new()
	_dip_council_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dip_council_list.add_theme_constant_override("separation", 6)
	cv.add_child(_dip_council_list)
	var c_btns := HBoxContainer.new()
	c_btns.alignment = BoxContainer.ALIGNMENT_END
	c_btns.add_theme_constant_override("separation", 10)
	cv.add_child(c_btns)
	var c_solo := Button.new()
	c_solo.text = "Остаться одному"
	c_solo.custom_minimum_size = Vector2(150.0, 36.0)
	JapaneseUiTheme.apply_urushi_button(c_solo, Color.WHITE, 13, 6, false, false)
	c_solo.pressed.connect(func() -> void:
		_dip_council_selected.clear()
		_dip_council_modal.visible = false
		_play_click()
	)
	c_btns.add_child(c_solo)
	var c_send := Button.new()
	c_send.text = "Отправить предложения"
	c_send.custom_minimum_size = Vector2(190.0, 36.0)
	JapaneseUiTheme.apply_hanko_button(c_send, 16, 6, Color.WHITE, true)
	c_send.pressed.connect(func() -> void:
		for t_k in _dip_council_selected.keys():
			if bool(_dip_council_selected[t_k]):
				_cmd_dip_propose(int(t_k))
		_dip_council_modal.visible = false
		_play_click()
	)
	c_btns.add_child(c_send)

	# 5. Break Partnership Confirmation Modal
	_dip_break_modal = PanelContainer.new()
	_dip_break_modal.set_anchors_preset(Control.PRESET_CENTER)
	_dip_break_modal.offset_left = -220.0
	_dip_break_modal.offset_right = 220.0
	_dip_break_modal.offset_top = -140.0
	_dip_break_modal.offset_bottom = 140.0
	_dip_break_modal.visible = false
	_dip_break_modal.add_theme_stylebox_override("panel", JapaneseUiTheme.make_washi_scroll(18, 16, Color.WHITE))
	_root.add_child(_dip_break_modal)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 10)
	_dip_break_modal.add_child(bv)
	var b_title := Label.new()
	b_title.text = "Разорвать партнёрство?"
	JapaneseUiTheme.style_display_label(b_title, 20, JapaneseUiTheme.COL_CRIMSON_INK, false)
	bv.add_child(b_title)
	_dip_break_body = Label.new()
	_dip_break_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(_dip_break_body, 13, JapaneseUiTheme.COL_SUMI_INK, false)
	bv.add_child(_dip_break_body)
	_dip_break_picks = VBoxContainer.new()
	_dip_break_picks.add_theme_constant_override("separation", 5)
	bv.add_child(_dip_break_picks)
	var b_row := HBoxContainer.new()
	b_row.alignment = BoxContainer.ALIGNMENT_END
	b_row.add_theme_constant_override("separation", 8)
	bv.add_child(b_row)
	var b_no := Button.new()
	b_no.text = "Отмена"
	b_no.custom_minimum_size = Vector2(110.0, 34.0)
	JapaneseUiTheme.apply_urushi_button(b_no, Color.WHITE, 13, 6, false, false)
	b_no.pressed.connect(func() -> void:
		_dip_break_modal.visible = false
		_play_click()
	)
	b_row.add_child(b_no)
	var b_yes := Button.new()
	b_yes.text = "Разорвать союз"
	b_yes.custom_minimum_size = Vector2(150.0, 34.0)
	JapaneseUiTheme.apply_hanko_button(b_yes, 16, 6, Color.WHITE, true)
	b_yes.pressed.connect(func() -> void:
		if _dip_break_target >= 0:
			_cmd_dip_break(_dip_break_target)
		_dip_break_modal.visible = false
		_play_click()
	)
	b_row.add_child(b_yes)

	# 6. Mutual Betrayal Warning Modal (victim & attacker)
	_dip_betrayal_modal = PanelContainer.new()
	_dip_betrayal_modal.set_anchors_preset(Control.PRESET_CENTER)
	_dip_betrayal_modal.offset_left = -230.0
	_dip_betrayal_modal.offset_right = 230.0
	_dip_betrayal_modal.offset_top = -125.0
	_dip_betrayal_modal.offset_bottom = 125.0
	_dip_betrayal_modal.visible = false
	_dip_betrayal_modal.add_theme_stylebox_override("panel", JapaneseUiTheme.make_washi_scroll(18, 16, Color.WHITE))
	_root.add_child(_dip_betrayal_modal)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 10)
	_dip_betrayal_modal.add_child(tv)
	_dip_betrayal_title = Label.new()
	JapaneseUiTheme.style_display_label(_dip_betrayal_title, 20, JapaneseUiTheme.COL_CRIMSON_INK, false)
	tv.add_child(_dip_betrayal_title)
	_dip_betrayal_body = Label.new()
	_dip_betrayal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(_dip_betrayal_body, 14, JapaneseUiTheme.COL_SUMI_INK, false)
	tv.add_child(_dip_betrayal_body)
	var t_row := HBoxContainer.new()
	t_row.alignment = BoxContainer.ALIGNMENT_END
	t_row.add_theme_constant_override("separation", 10)
	tv.add_child(t_row)
	_dip_betrayal_no_btn = Button.new()
	_dip_betrayal_no_btn.text = "Оставить союз"
	_dip_betrayal_no_btn.custom_minimum_size = Vector2(150.0, 34.0)
	JapaneseUiTheme.apply_urushi_button(_dip_betrayal_no_btn, Color.WHITE, 13, 6, false, false)
	_dip_betrayal_no_btn.pressed.connect(func() -> void:
		if _dip_betrayal_is_attacker and _dip_betrayal_partner >= 0:
			_cmd_dip_cancel_attack(_dip_betrayal_partner)
		_dip_betrayal_modal.visible = false
		_play_click()
	)
	t_row.add_child(_dip_betrayal_no_btn)
	_dip_betrayal_yes_btn = Button.new()
	_dip_betrayal_yes_btn.text = "Разорвать союз"
	_dip_betrayal_yes_btn.custom_minimum_size = Vector2(160.0, 34.0)
	JapaneseUiTheme.apply_hanko_button(_dip_betrayal_yes_btn, 16, 6, Color.WHITE, true)
	_dip_betrayal_yes_btn.pressed.connect(func() -> void:
		if _dip_betrayal_partner >= 0:
			_cmd_dip_break(_dip_betrayal_partner)
		_dip_betrayal_modal.visible = false
		_play_click()
	)
	t_row.add_child(_dip_betrayal_yes_btn)


func _open_diplomacy_break_modal(preferred_partner: int) -> void:
	if _dip_break_modal == null or world == null:
		return
	var hud_st: Dictionary = _fetch_hud_state()
	var snap: Dictionary = world.latest_snapshot
	var p_arr: Array = _get_players_info_list(hud_st, snap)
	var lt: int = world.local_team
	var lp: Dictionary = world.get_local_player_dict()
	var allied_mask: int = _get_local_allied_mask(hud_st, snap, lp)
	var partners: Array[Dictionary] = []
	for pv in p_arr:
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var pt: int = int(pd.get("team", -1))
		if pt >= 0 and pt != lt and not bool(pd.get("defeated", false)) and (allied_mask & (1 << pt)) != 0:
			partners.append(pd)
	if partners.is_empty():
		return

	for c in _dip_break_picks.get_children():
		c.queue_free()

	if preferred_partner >= 0:
		_dip_break_target = preferred_partner
	else:
		_dip_break_target = int(partners[0].get("team", -1))

	if partners.size() > 1 and preferred_partner < 0:
		_dip_break_picks.visible = true
		for pd in partners:
			var pt: int = int(pd.get("team", -1))
			var pnm: String = str(pd.get("name", "Клан %d" % (pt + 1)))
			var pbtn := _make_compact_btn("Разорвать с: %s" % pnm, "", Vector2(0.0, 28.0), Color(0.24, 0.14, 0.14, 0.95), 12, pt == _dip_break_target, false)
			var cap_pt: int = pt
			var cap_nm: String = pnm
			pbtn.pressed.connect(func() -> void:
				_dip_break_target = cap_pt
				_dip_break_body.text = "Союз с кланом %s будет мгновенно разорван. Вы сразу перестанете видеть друг друга и станете врагами." % cap_nm
				_play_click()
			)
			_dip_break_picks.add_child(pbtn)
	else:
		_dip_break_picks.visible = false

	var target_name: String = "партнёром"
	for pd in partners:
		if int(pd.get("team", -1)) == _dip_break_target:
			target_name = str(pd.get("name", target_name))
			break
	_dip_break_body.text = "Союз с кланом %s будет мгновенно разорван. Общий обзор прекратится сразу же, а бывшие партнёры станут врагами." % target_name
	_dip_break_modal.visible = true


func _refresh_diplomacy_live(hud_st: Dictionary, snap: Dictionary) -> void:
	if _dip_top_bar == null or world == null:
		return
	var is_dip: bool = bool(hud_st.get("diplomacy_mode", snap.get("diplomacy_mode", false)))
	_dip_top_bar.visible = is_dip
	if not is_dip:
		if _dip_panel != null:
			_dip_panel.visible = false
		if _dip_offer_bar != null:
			_dip_offer_bar.visible = false
		return

	var lt: int = world.local_team
	var lp: Dictionary = world.get_local_player_dict()
	var allied_mask: int = _get_local_allied_mask(hud_st, snap, lp)
	var other_allies_mask: int = allied_mask & ~(1 << lt)
	if _dip_break_top_btn != null:
		_dip_break_top_btn.visible = (other_allies_mask != 0)

	var p_arr: Array = _get_players_info_list(hud_st, snap)

	# Populate start-of-match Diplomacy Council modal once
	if not _dip_council_shown and int(snap.get("tick", 0)) >= 1 and not p_arr.is_empty():
		_dip_council_shown = true
		if _dip_council_list != null and _dip_council_modal != null:
			for c in _dip_council_list.get_children():
				c.queue_free()
			_dip_council_selected.clear()
			for pv in p_arr:
				if not (pv is Dictionary):
					continue
				var pd: Dictionary = pv as Dictionary
				var pt: int = int(pd.get("team", -1))
				if pt < 0 or pt == lt or bool(pd.get("defeated", false)):
					continue
				var nm: String = str(pd.get("name", "Клан %d" % (pt + 1)))
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 8)
				_dip_council_list.add_child(row)
				var sw := ColorRect.new()
				sw.custom_minimum_size = Vector2(10.0, 26.0)
				sw.color = Color.html(str(pd.get("color_hex", "#cccccc")))
				row.add_child(sw)
				var nl := Label.new()
				nl.text = nm
				nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				JapaneseUiTheme.style_sumi_label(nl, 14, JapaneseUiTheme.COL_SUMI_INK, true)
				row.add_child(nl)
				var chk := CheckBox.new()
				chk.text = "Предложить союз"
				chk.add_theme_color_override("font_color", JapaneseUiTheme.COL_SUMI_INK)
				chk.add_theme_color_override("font_hover_color", JapaneseUiTheme.COL_CRIMSON_INK)
				chk.add_theme_color_override("font_pressed_color", JapaneseUiTheme.COL_CRIMSON_INK)
				var cap_pt: int = pt
				chk.toggled.connect(func(on: bool) -> void:
					_dip_council_selected[cap_pt] = on
				)
				row.add_child(chk)
			_dip_council_modal.visible = true

	# Incoming Proposal Banner
	var pend_in_mask: int = int(hud_st.get("local_pending_proposal_mask", snap.get("local_pending_proposal_mask", lp.get("pending_proposal_mask", 0))))
	if _dip_offer_bar != null:
		var offer_team: int = -1
		var offer_name: String = ""
		for pv in p_arr:
			if pv is Dictionary:
				var pd: Dictionary = pv as Dictionary
				var pt: int = int(pd.get("team", -1))
				if pt >= 0 and pt != lt and not bool(pd.get("defeated", false)) and (pend_in_mask & (1 << pt)) != 0:
					offer_team = pt
					offer_name = str(pd.get("name", "Клан %d" % (pt + 1)))
					break
		_dip_offer_from = offer_team
		_dip_offer_bar.visible = (offer_team >= 0)
		if offer_team >= 0 and _dip_offer_lbl != null:
			_dip_offer_lbl.text = "%s предлагает дипломатический союз и общий обзор!" % offer_name

	# Live Diplomacy Panel
	if _dip_panel != null and _dip_panel.visible and _dip_panel_list != null:
		var sig_arr: Array[String] = []
		for pv in p_arr:
			if pv is Dictionary:
				var pd: Dictionary = pv as Dictionary
				sig_arr.append("%d:%d:%d:%d" % [int(pd.get("team", -1)), 1 if bool(pd.get("defeated", false)) else 0, int(pd.get("allied_mask", 0)), int(pd.get("pending_proposal_mask", 0))])
		var dsig: String = "%d|%d|%s" % [allied_mask, pend_in_mask, ",".join(sig_arr)]
		if _dip_panel_sig != dsig:
			_dip_panel_sig = dsig
			for c in _dip_panel_list.get_children():
				c.queue_free()
			for pv in p_arr:
				if not (pv is Dictionary):
					continue
				var pd: Dictionary = pv as Dictionary
				var pt: int = int(pd.get("team", -1))
				if pt < 0 or pt == lt:
					continue
				var defd: bool = bool(pd.get("defeated", false))
				var is_ally_p: bool = (allied_mask & (1 << pt)) != 0
				var has_in_prop: bool = (pend_in_mask & (1 << pt)) != 0
				var their_in_mask: int = int(pd.get("pending_proposal_mask", 0))
				var has_out_prop: bool = (their_in_mask & (1 << lt)) != 0
				var nm: String = str(pd.get("name", "Клан %d" % (pt + 1)))

				var rp := PanelContainer.new()
				rp.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.09, 0.11, 0.14, 0.94), Color(0.28, 0.78, 1.0, 0.75) if is_ally_p else COL_GOLD_LINE, 6, 1, 8, 5))
				_dip_panel_list.add_child(rp)
				var hb := HBoxContainer.new()
				hb.add_theme_constant_override("separation", 6)
				rp.add_child(hb)

				var sw := ColorRect.new()
				sw.custom_minimum_size = Vector2(8.0, 22.0)
				sw.color = Color.html(str(pd.get("color_hex", "#cccccc")))
				hb.add_child(sw)
				var nlbl := Label.new()
				nlbl.text = nm
				nlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				JapaneseUiTheme.style_ui_bold_label(nlbl, 12, Color(0.76, 0.92, 1.0) if is_ally_p else Color.WHITE)
				hb.add_child(nlbl)

				var cap_pt: int = pt
				if defd:
					var dl := Label.new()
					dl.text = "Повержен"
					JapaneseUiTheme.style_ui_bold_label(dl, 11, COL_MUTED)
					hb.add_child(dl)
				elif is_ally_p:
					var st_l := Label.new()
					st_l.text = "Партнёр"
					JapaneseUiTheme.style_ui_bold_label(st_l, 11, Color(0.42, 0.88, 1.0))
					hb.add_child(st_l)
					var br_b := _make_compact_btn("Разорвать", "", Vector2(88.0, 24.0), Color(0.44, 0.11, 0.11, 0.96), 11, false, false)
					br_b.pressed.connect(func() -> void:
						_open_diplomacy_break_modal(cap_pt)
						_play_click()
					)
					hb.add_child(br_b)
				elif has_in_prop:
					var ab := _make_compact_btn("Принять", "", Vector2(74.0, 24.0), Color(0.14, 0.40, 0.24, 0.96), 11, false, false)
					ab.pressed.connect(func() -> void:
						_cmd_dip_respond(cap_pt, true)
						_play_click()
					)
					hb.add_child(ab)
					var db := _make_compact_btn("Нет", "", Vector2(44.0, 24.0), Color(0.36, 0.14, 0.14, 0.96), 11, false, false)
					db.pressed.connect(func() -> void:
						_cmd_dip_respond(cap_pt, false)
						_play_click()
					)
					hb.add_child(db)
				elif has_out_prop:
					var wl := Label.new()
					wl.text = "Запрос отправлен"
					JapaneseUiTheme.style_ui_bold_label(wl, 11, COL_GOLD_BRIGHT)
					hb.add_child(wl)
				else:
					var pb := _make_compact_btn("Предложить союз", "", Vector2(126.0, 24.0), Color(0.14, 0.24, 0.36, 0.96), 11, false, false)
					pb.pressed.connect(func() -> void:
						_cmd_dip_propose(cap_pt)
						_play_click()
					)
					hb.add_child(pb)


func on_diplomacy_event(ev: Dictionary) -> void:
	if world == null:
		return
	var ev_type: String = str(ev.get("type", ""))
	var ev_team: int = int(ev.get("team", -1))
	var detail: String = str(ev.get("detail", ""))
	var lt: int = world.local_team
	if ev_type == "diplomacy_proposal":
		if ev_team == lt:
			push_toast("Новое предложение дипломатического союза!", Color(0.45, 0.85, 1.0), 4.0)
	elif ev_type == "diplomacy_formed":
		if ev_team == lt:
			push_toast("Заключён дипломатический союз! Общий обзор активирован.", Color(0.38, 0.92, 0.72), 4.2)
	elif ev_type == "diplomacy_broken":
		if ev_team == lt:
			push_toast("Союз разорван — общий обзор прекращён, вы снова враги!", Color(0.98, 0.38, 0.32), 4.5)
	elif ev_type == "diplomacy_betrayal":
		var parts: PackedStringArray = detail.split(":")
		if parts.size() >= 4:
			var atk_t: int = int(parts[0])
			var vic_t: int = int(parts[1])
			var atk_nm: String = parts[2]
			var vic_nm: String = parts[3]
			if lt == vic_t and _dip_betrayal_modal != null:
				_dip_betrayal_partner = atk_t
				_dip_betrayal_is_attacker = false
				_dip_betrayal_title.text = "Нападение партнёра!"
				_dip_betrayal_body.text = "На вас напал ваш партнёр %s! Разорвать дипломатический союз и отключить общий обзор?" % atk_nm
				_dip_betrayal_no_btn.text = "Оставить союз"
				_dip_betrayal_yes_btn.text = "Разорвать союз"
				_dip_betrayal_modal.visible = true
			elif lt == atk_t and _dip_betrayal_modal != null:
				_dip_betrayal_partner = vic_t
				_dip_betrayal_is_attacker = true
				_dip_betrayal_title.text = "Атака по партнёру!"
				_dip_betrayal_body.text = "Вы атаковали своего партнёра %s! Хотите разорвать дипломатический союз?" % vic_nm
				_dip_betrayal_no_btn.text = "Прекратить атаку"
				_dip_betrayal_yes_btn.text = "Разорвать союз"
				_dip_betrayal_modal.visible = true


class _SmartTooltipCaret extends Control:
	var pointing_down: bool = true
	var fill_col: Color = Color(0.052, 0.046, 0.062, 0.968)
	var border_col: Color = Color(0.820, 0.678, 0.380, 0.88)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 4.0 or h < 3.0:
			return
		var pts: PackedVector2Array
		if pointing_down:
			pts = PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w * 0.5, h)])
			draw_colored_polygon(pts, fill_col)
			draw_line(Vector2(0.0, 0.0), Vector2(w * 0.5, h), border_col, 1.8, true)
			draw_line(Vector2(w, 0.0), Vector2(w * 0.5, h), border_col, 1.8, true)
		else:
			pts = PackedVector2Array([Vector2(w * 0.5, 0.0), Vector2(w, h), Vector2(0.0, h)])
			draw_colored_polygon(pts, fill_col)
			draw_line(Vector2(0.0, h), Vector2(w * 0.5, 0.0), border_col, 1.8, true)
			draw_line(Vector2(w, h), Vector2(w * 0.5, 0.0), border_col, 1.8, true)


class _MinimapPingOverlay extends Control:
	var world: WorldController
	var pings: Array[Dictionary] = []

	func add_ping(world_pos: Vector3, col: Color, dur: float = 2.4) -> void:
		if pings.size() >= 16:
			pings.remove_at(0)
		pings.append({ "pos": world_pos, "col": col, "age": 0.0, "dur": maxf(0.4, dur) })
		queue_redraw()

	func _process(delta: float) -> void:
		if pings.is_empty():
			return
		var dt: float = minf(delta, 0.05)
		var i: int = pings.size() - 1
		while i >= 0:
			var p: Dictionary = pings[i]
			var age: float = float(p["age"]) + dt
			if age >= float(p["dur"]):
				pings.remove_at(i)
			else:
				p["age"] = age
			i -= 1
		queue_redraw()

	func _draw() -> void:
		if world == null or pings.is_empty() or size.x < 8.0 or size.y < 8.0:
			return
		var half: float = world.world_size * 0.5
		var inv_w: float = 1.0 / maxf(1.0, world.world_size)
		for p in pings:
			var wp: Vector3 = p["pos"] as Vector3
			var col: Color = p["col"] as Color
			var age: float = float(p["age"])
			var dur: float = maxf(0.4, float(p["dur"]))
			var t: float = clampf(age / dur, 0.0, 1.0)
			var mp := Vector2(
				clampf((wp.x + half) * inv_w * size.x, 4.0, size.x - 4.0),
				clampf((wp.z + half) * inv_w * size.y, 4.0, size.y - 4.0)
			)
			# Primary expanding sonar ring
			var wave1: float = fmod(t * 2.2, 1.0)
			var r1: float = lerpf(4.0, 26.0, wave1)
			var a1: float = (1.0 - wave1) * (1.0 - t * 0.45)
			var c1 := Color(col.r, col.g, col.b, a1 * 0.95)
			draw_arc(mp, r1, 0.0, TAU, 28, c1, 2.2, true)
			# Secondary echo ring
			var wave2: float = fmod(t * 2.2 + 0.48, 1.0)
			var r2: float = lerpf(3.0, 20.0, wave2)
			var a2: float = (1.0 - wave2) * (1.0 - t * 0.55)
			var c2 := Color(1.0, 0.90, 0.52, a2 * 0.72)
			draw_arc(mp, r2, 0.0, TAU, 24, c2, 1.4, true)
			# Pulsing center alert diamond
			var pulse_r: float = 3.2 + 1.4 * absf(sin(age * 8.0))
			var core_a: float = clampf((1.0 - t) * 1.4, 0.0, 1.0)
			var dia := PackedVector2Array([
				mp + Vector2(0.0, -pulse_r),
				mp + Vector2(pulse_r, 0.0),
				mp + Vector2(0.0, pulse_r),
				mp + Vector2(-pulse_r, 0.0),
			])
			draw_colored_polygon(dia, Color(col.r, col.g, col.b, core_a))
			draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(1.0, 0.96, 0.80, core_a), 1.1, true)
