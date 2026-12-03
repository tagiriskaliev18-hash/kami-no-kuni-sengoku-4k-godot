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
	1: { "roman": "I",   "name": "Яёй",      "kanji": "弥生", "icon": "icons/age_feudal.png" },
	2: { "roman": "II",  "name": "Хэйан",    "kanji": "平安", "icon": "icons/age_heian.png" },
	3: { "roman": "III", "name": "Камакура", "kanji": "鎌倉", "icon": "icons/age_kamakura.png" },
	4: { "roman": "IV",  "name": "Сэнгоку",  "kanji": "戦国", "icon": "icons/age_sengoku.png" },
}

const BUILD_CATEGORIES := [
	{
		"name": "Экономика",
		"keys": ["town_center", "tc", "house", "farm", "mill", "lumber_camp", "mining_camp", "market"],
	},
	{
		"name": "Армия",
		"keys": ["dojo", "archery", "stable", "forge", "castle"],
	},
	{
		"name": "Оборона",
		"keys": ["watch_tower", "tower", "wall", "gate"],
	},
	{
		"name": "Духи",
		"keys": ["shrine", "hero_altar", "demon_barracks"],
	},
]

const SANDBOX_UNIT_CATEGORIES := [
	{
		"name": "Воины",
		"keys": ["villager", "ashigaru", "samurai", "yumi", "cavalry", "shinobi", "sohei", "teppo", "daimyo", "ozutsu"],
	},
	{
		"name": "Кланы",
		"keys": ["oda_tanegashima", "takeda_akazonae", "tokugawa_hatamoto", "iga_jonin", "uesugi_yamabushi"],
	},
	{
		"name": "Герои",
		"keys": ["hero_dzumamoto", "hero_shiro", "hero_onijutsu", "kansai_dragon", "terracotta_warrior"],
	},
	{
		"name": "Демоны",
		"keys": ["demon_akuryo", "demon_jorogumo", "demon_ondeko", "demon_suuiba"],
	},
]

const KITSUNE_MILESTONES := [
	{ "tier": 500, "title": "+400 Золота и 2 Ямабуси",   "sub": "Ниже 500: −400 золота и переход дара врагу" },
	{ "tier": 400, "title": "+20% урон и реген 2 HP/с",  "sub": "Священная аура армии · ниже 400 отключается" },
	{ "tier": 300, "title": "3 Монаха Сохэя в дар",      "sub": "Ниже 300: отряды переходят на сторону врага" },
	{ "tier": 200, "title": "+28% скорость добычи",      "sub": "Благодать урожая · ниже 200 отключается" },
	{ "tier": 100, "title": "+250 Риса и +200 Дерева",   "sub": "Ниже 100: ресурсы изымаются обратно в долг" },
]

const ONI_MILESTONES := [
	{ "tier": 500, "title": "+450 Золота и 2 Акадзонаэ", "sub": "Ниже 500: −450 золота и переход дара врагу" },
	{ "tier": 400, "title": "+35% урон демонам",         "sub": "Кровавая мощь демонов · ниже 400 отключается" },
	{ "tier": 300, "title": "3 Багровых Самурая",        "sub": "Ниже 300: отряды переходят на сторону врага" },
	{ "tier": 200, "title": "Казармы Демонов · 鬼兵舎",   "sub": "Открывает Казармы Демонов и +15% урона демонам" },
	{ "tier": 100, "title": "+250 Золота и +150 Камня",  "sub": "Ниже 100: ресурсы изымаются обратно в долг" },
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
var _karma_modal: Control
var _karma_scroll_wrap: Control
var _karma_scroll_card: PanelContainer

# Top floating pill bar widgets
var _lbl_wood: Label
var _lbl_food: Label
var _lbl_gold: Label
var _lbl_stone: Label
var _lbl_pop: Label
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
var _sandbox_cat_idx: int = 0
var _sandbox_ai_enabled: bool = false
var _sandbox_team_ally_btn: Button
var _sandbox_team_enemy_btn: Button
var _sandbox_batch_1_btn: Button
var _sandbox_batch_5_btn: Button
var _sandbox_ai_btn: Button
var _sandbox_tab_btns: Array[Button] = []
var _sandbox_unit_grid: GridContainer
var _sim_method_arities: Dictionary = {}

# Telemetry [F3] with EMA-smoothed FPS
var _perf_panel: PanelContainer
var _perf_lbl: Label
var _fps_warmup: float = 0.0
var _ema_fps: float = 60.0
var _ema_initialized: bool = false

# Banners & Victory Overlay
var _mode_banner: PanelContainer
var _mode_lbl: Label
var _quest_banner: PanelContainer
var _quest_lbl: Label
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
var _sacred_owners_initialized: bool = false

var _ui_accum: float = 0.0
var _hud_visible: bool = true
var _perf_visible: bool = false
var _paused_by_modal: bool = false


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
	_build_bottom_resizable_shell()
	_build_multiplayer_chat_overlay()
	_build_hero_and_clan_quick_strip()
	_build_telemetry_panel()
	_build_mode_and_quest_banners()

	_bind_network_manager()

	_calligraphy_banner = JapaneseUiTheme.create_calligraphy_banner()
	_root.add_child(_calligraphy_banner)

	if _is_training_mode():
		_build_training_sandbox_panel()

	_build_karma_scroll_modal()
	_build_victory_overlay()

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
	if cam_input.has_signal("toast_notice") and not cam_input.is_connected("toast_notice", _on_toast_notice):
		cam_input.connect("toast_notice", _on_toast_notice)
	if world.has_signal("toast_notice") and not world.is_connected("toast_notice", _on_toast_notice):
		world.connect("toast_notice", _on_toast_notice)

	world.selection_changed.connect(_on_selection_changed)
	world.time_phase_changed.connect(_on_time_phase_changed)
	if not world.get_time_phase_name().is_empty():
		_on_time_phase_changed(world.get_time_phase_name())

	cam_input.mode_changed.connect(_on_mode_changed)
	cam_input.pause_requested.connect(toggle_pause_modal)
	cam_input.toggle_hud_requested.connect(_toggle_hud_visibility)
	cam_input.toggle_perf_requested.connect(_toggle_perf_visibility)
	if cam_input.has_signal("toggle_karma_requested"):
		cam_input.toggle_karma_requested.connect(toggle_karma_modal)

	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_responsive_layout):
		vp.size_changed.connect(_update_responsive_layout)
	_set_hud_bottom_height(_hud_bottom_height, true)
	_set_perf_visibility(_perf_visible)

	_refresh_selection_and_commands(true)
	_refresh_hud_live()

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
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("perf_overlay_changed") and gs.is_connected("perf_overlay_changed", _on_gs_perf_overlay_changed):
		gs.disconnect("perf_overlay_changed", _on_gs_perf_overlay_changed)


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

	# Non-blocking Tactical Sacred Reward Toast fade & clean vertical placement
	if _sacred_toast_panel != null and _sacred_toast_panel.visible:
		_sacred_toast_timer = maxf(0.0, _sacred_toast_timer - delta)
		var top_y: float = 114.0 if (_mode_banner != null and _mode_banner.visible) else 74.0
		_sacred_toast_panel.offset_top = top_y
		_sacred_toast_panel.offset_bottom = top_y + 36.0
		if _sacred_toast_timer <= 0.0:
			_sacred_toast_panel.visible = false
		else:
			_sacred_toast_panel.modulate.a = clampf(_sacred_toast_timer / 0.65, 0.0, 1.0) if _sacred_toast_timer < 0.65 else 1.0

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

	# Responsive 4-Medallion Celestial Brush Inkwell Width + Enso Scale (clean at 1280x720 AND 1920x1080+)
	var brush_w: float = clampf(h * 1.74, 278.0, minf(368.0, sz.x * 0.275))
	if _brush_card != null:
		_brush_card.custom_minimum_size = Vector2(brush_w, h)
	var ring_sz: float = clampf(minf(h * 0.31, (brush_w - 40.0) * 0.24), 44.0, 66.0)
	var icon_sz: float = clampf(ring_sz - 12.0, 32.0, 52.0)
	for rc in _brush_ring_controls:
		if is_instance_valid(rc):
			rc.custom_minimum_size = Vector2(ring_sz, ring_sz)
	for ifr in _brush_icon_frames:
		if is_instance_valid(ifr):
			ifr.custom_minimum_size = Vector2(icon_sz, icon_sz)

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

	# Shift Quest Banner cleanly if Training Sandbox occupies top-right
	if _quest_banner != null and _is_training_mode():
		var right_shift: float = -476.0 if (_sandbox_panel != null and _sandbox_panel.visible) else -192.0
		_quest_banner.offset_left = right_shift - 320.0
		_quest_banner.offset_right = right_shift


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
	b.clip_text = allow_clip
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
	include_pop: bool = false
) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if not override_text.is_empty():
		var lbl := Label.new()
		lbl.text = override_text
		JapaneseUiTheme.style_ui_bold_label(lbl, 12, override_col)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)
		return row

	var specs := [
		{ "k": "wood",  "col": COL_RES_WOOD,  "txt": Color(0.92, 0.78, 0.58) },
		{ "k": "food",  "col": COL_RES_FOOD,  "txt": Color(0.99, 0.85, 0.52) },
		{ "k": "gold",  "col": COL_RES_GOLD,  "txt": Color(1.00, 0.91, 0.46) },
		{ "k": "stone", "col": COL_RES_STONE, "txt": Color(0.84, 0.89, 0.96) },
	]

	var any_cost: bool = false
	for sp in specs:
		var amt: int = int(meta.get(sp["k"], 0))
		if amt <= 0:
			continue
		any_cost = true
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 3)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE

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
		JapaneseUiTheme.style_ui_bold_label(num, 12, sp["txt"] as Color)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(num)
		row.add_child(chip)

	if include_pop:
		var pop_c: int = int(meta.get("pop_cost", 0))
		if pop_c > 0:
			var plbl := Label.new()
			plbl.text = "· %d" % pop_c
			plbl.add_theme_font_size_override("font_size", 11)
			plbl.add_theme_color_override("font_color", COL_MUTED)
			plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(plbl)

	if not any_cost:
		var flbl := Label.new()
		flbl.text = "Без затрат"
		flbl.add_theme_font_size_override("font_size", 12)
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
	var b := Button.new()
	b.custom_minimum_size = Vector2(min_sz.x, maxf(min_sz.y, 68.0))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = disabled
	_apply_button_styles(b, accent, COL_GOLD_LINE if active else COL_GOLD_SOFT, 7, 1, 7, 5, active)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 7
	hb.offset_right = -7
	hb.offset_top = 5
	hb.offset_bottom = -5
	hb.add_theme_constant_override("separation", 9)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)

	if not icon_path.is_empty():
		var bsz: float = 56.0 if b.custom_minimum_size.y >= 68.0 else 52.0
		var isz: float = bsz - 6.0
		var badge := _make_ink_icon_badge(icon_path, bsz, isz, COL_GOLD_LINE if active else COL_GOLD_SOFT, false, disabled)
		hb.add_child(badge["frame"])

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.clip_text = false
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	JapaneseUiTheme.style_ui_bold_label(
		t_lbl, 14,
		Color(0.60, 0.56, 0.50, 0.78) if disabled else (COL_GOLD_BRIGHT if active else COL_HEADING)
	)
	t_lbl.add_theme_constant_override("line_spacing", -1)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)

	if not cost_meta.is_empty():
		var override_txt: String = subtitle if disabled else ""
		var override_c: Color = Color(0.92, 0.52, 0.44, 0.96) if disabled else sub_color
		vb.add_child(_make_cost_pills_row(cost_meta, override_txt, override_c, include_pop))
	elif not subtitle.is_empty():
		var s_lbl := Label.new()
		s_lbl.text = subtitle
		s_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s_lbl.clip_text = false
		s_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		s_lbl.add_theme_font_size_override("font_size", 12)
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
		hk_lbl.offset_left = -24.0
		hk_lbl.offset_right = -6.0
		hk_lbl.offset_top = 3.0
		hk_lbl.offset_bottom = 18.0
		hk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		JapaneseUiTheme.style_ui_bold_label(hk_lbl, 11, Color(0.96, 0.85, 0.50, 0.85))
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
	bar.offset_top = 6.0
	bar.offset_bottom = 66.0
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_stylebox_override("panel", JapaneseUiTheme.make_sumi_top_ribbon(22, 6, Color(1.0, 1.0, 1.0, 0.96)))
	_root.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	bar.add_child(hbox)

	_lbl_wood = _add_res_chip(hbox, "wood", "Дерево", "Дерево и бамбук", Color(0.95, 0.80, 0.58))
	_lbl_food = _add_res_chip(hbox, "rice", "Рис", "Рис и продовольствие", Color(1.00, 0.88, 0.54))
	_lbl_gold = _add_res_chip(hbox, "gold", "Золото", "Золото Кобан", Color(1.00, 0.90, 0.38))
	_lbl_stone = _add_res_chip(hbox, "stone", "Камень", "Камень Исигаки", Color(0.86, 0.91, 0.97))
	_lbl_pop = _add_res_chip(hbox, "pop", "Люди", "Население и лимит", COL_HEADING)
	_lbl_spirit = _add_res_chip(hbox, "spirit", "Дух", "Дух Ками для Небесной Кисти", COL_SPIRIT)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Top-Bar Sacred Torii Counter & 180s Ascension Countdown Pill (clickable to focus Torii!)
	_torii_pill_btn = Button.new()
	_torii_pill_btn.name = "TopSacredToriiPill"
	_torii_pill_btn.custom_minimum_size = Vector2(118.0, 38.0)
	_torii_pill_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_torii_pill_btn.tooltip_text = "Священные Тории (клик — перейти к святилищу)\nКаждый захваченный Тории приносит +1.5 Золота/с и +0.6 Духа/с.\nУдержите все 3 Тории 3:00 для победы «Божественное Вознесение»!"
	_apply_button_styles(_torii_pill_btn, Color(0.11, 0.082, 0.11, 0.94), COL_GOLD_LINE, 8, 1, 10, 4, false)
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
	_torii_icon_ctrl.custom_minimum_size = Vector2(20.0, 20.0)
	_torii_icon_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_torii_icon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	torii_row.add_child(_torii_icon_ctrl)

	_torii_lbl = Label.new()
	_torii_lbl.text = "Тории 0/3"
	_torii_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	JapaneseUiTheme.style_ui_bold_label(_torii_lbl, 14, COL_HEADING)
	torii_row.add_child(_torii_lbl)

	# Compact Live Multiplayer Ping Pill (visible ONLY in multiplayer matches)
	_net_ping_pill = PanelContainer.new()
	_net_ping_pill.name = "MultiplayerPingPill"
	_net_ping_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_net_ping_pill.visible = _is_net_in_game()
	_net_ping_pill.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER_DEEP, COL_GOLD_LINE, 8, 1, 10, 4))
	hbox.add_child(_net_ping_pill)

	_net_ping_lbl = Label.new()
	_net_ping_lbl.text = "● Render · 0 ms"
	JapaneseUiTheme.style_ui_bold_label(_net_ping_lbl, 13, Color(0.30, 0.90, 0.56))
	_net_ping_pill.add_child(_net_ping_lbl)

	# Era Medallion Pill
	var age_pill := PanelContainer.new()
	age_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	age_pill.add_theme_stylebox_override("panel", _make_lacquer_style(Color(0.08, 0.068, 0.092, 0.90), COL_GOLD_LINE, 8, 1, 10, 4))
	hbox.add_child(age_pill)

	var era_box := HBoxContainer.new()
	era_box.add_theme_constant_override("separation", 8)
	age_pill.add_child(era_box)

	var era_badge := _make_ink_icon_badge("icons/age_feudal.png", 32.0, 26.0, COL_GOLD_LINE, true)
	_era_icon = era_badge["icon"] as TextureRect
	era_box.add_child(era_badge["frame"])

	_lbl_era = Label.new()
	_lbl_era.text = "I · 弥生 Яёй"
	JapaneseUiTheme.style_display_label(_lbl_era, 15, COL_GOLD_BRIGHT, false)
	era_box.add_child(_lbl_era)

	hbox.add_child(_make_hairline_v(COL_GOLD_SOFT))

	_lbl_timer = Label.new()
	_lbl_timer.text = "00:00"
	_lbl_timer.custom_minimum_size = Vector2(54.0, 0.0)
	_lbl_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	JapaneseUiTheme.style_ui_bold_label(_lbl_timer, 16, COL_HEADING, true)
	hbox.add_child(_lbl_timer)

	_btn_pause = _make_compact_btn("Пауза", "", Vector2(68, 34), COL_LACQUER_CARD, 14, false, false)
	_btn_pause.tooltip_text = "Пауза / Продолжить"
	_btn_pause.pressed.connect(_toggle_sim_pause)
	hbox.add_child(_btn_pause)

	_btn_speed = _make_compact_btn("1.0x", "", Vector2(54, 34), COL_LACQUER_CARD, 14, false, false)
	_btn_speed.tooltip_text = "Скорость игры"
	_btn_speed.pressed.connect(_cycle_speed)
	hbox.add_child(_btn_speed)

	_btn_time = _make_compact_btn("День", "", Vector2(76, 34), COL_LACQUER_CARD, 14, false, false)
	_btn_time.tooltip_text = "Сменить время суток [T]"
	_btn_time.pressed.connect(func() -> void:
		world.cycle_time_of_day()
		_play_click()
	)
	hbox.add_child(_btn_time)

	# Clean vermilion Menu button (NO FPS button clutter, NO [Esc] bracket clutter!)
	var pause_btn := _make_compact_btn("Меню", "", Vector2(92, 36), COL_VERMILION_BG, 15, false, false)
	JapaneseUiTheme.apply_hanko_button(pause_btn, 14, 5, Color.WHITE, true)
	pause_btn.tooltip_text = "Пауза и настройки [Esc]"
	pause_btn.pressed.connect(toggle_pause_modal)
	hbox.add_child(pause_btn)


func _add_res_chip(parent: Control, res_key: String, label_ru: String, tooltip: String, val_col: Color) -> Label:
	var hb := HBoxContainer.new()
	hb.tooltip_text = tooltip
	hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_theme_constant_override("separation", 8)

	# Large 36x36 transparent hand-painted watercolor icon directly on the dark sumi ribbon!
	var tr := TextureRect.new()
	tr.texture = JapaneseUiTheme.load_resource_icon(res_key)
	tr.custom_minimum_size = Vector2(36.0, 36.0)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tr)

	var tv := VBoxContainer.new()
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.add_theme_constant_override("separation", -3)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tv)

	var lbl := Label.new()
	lbl.text = "0"
	JapaneseUiTheme.style_ui_bold_label(lbl, 21, val_col, true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(lbl)

	var cap := Label.new()
	cap.text = label_ru
	JapaneseUiTheme.style_ui_bold_label(cap, 12, Color(0.84, 0.80, 0.72, 0.94), false)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(cap)

	parent.add_child(hb)
	return lbl


# =============================================================================
# 3. Interactive Left Kitsune <-> Oni Karma Card (with 100/200/300/400 ticks!)
# =============================================================================

func _build_left_karma_card() -> void:
	var card := PanelContainer.new()
	card.name = "KarmaInteractiveCard"
	card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	card.offset_left = 12
	card.offset_right = 136
	card.offset_top = -182
	card.offset_bottom = 178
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
		{ "val": "400", "frac": 0.2 },
		{ "val": "300", "frac": 0.4 },
		{ "val": "200", "frac": 0.6 },
		{ "val": "100", "frac": 0.8 },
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
		JapaneseUiTheme.style_ui_bold_label(tlbl, 11, COL_IVORY)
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
	_sel_pane.add_theme_constant_override("separation", 5)
	main_row.add_child(_sel_pane)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 10)
	_sel_pane.add_child(head_row)

	var p_badge := _make_ink_icon_badge("icons/civ_oda.png", 64.0, 56.0, COL_GOLD_LINE, false, false)
	_sel_portrait_frame = p_badge["frame"] as PanelContainer
	_sel_portrait = p_badge["icon"] as TextureRect
	head_row.add_child(_sel_portrait_frame)

	var head_v := VBoxContainer.new()
	head_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_v.add_theme_constant_override("separation", 2)
	head_row.add_child(head_v)

	_sel_name_lbl = Label.new()
	_sel_name_lbl.text = "Клан Сэнгоку"
	_sel_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_name_lbl.clip_text = false
	_sel_name_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	JapaneseUiTheme.style_display_label(_sel_name_lbl, 16, COL_GOLD_BRIGHT, false)
	_sel_name_lbl.add_theme_constant_override("line_spacing", -1)
	head_v.add_child(_sel_name_lbl)

	_sel_role_lbl = Label.new()
	_sel_role_lbl.text = "Ками но Куни"
	_sel_role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_role_lbl.clip_text = false
	_sel_role_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_sel_role_lbl.add_theme_font_size_override("font_size", 12)
	_sel_role_lbl.add_theme_constant_override("line_spacing", -1)
	_sel_role_lbl.add_theme_color_override("font_color", COL_MUTED)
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
	JapaneseUiTheme.style_ui_bold_label(_sel_queue_lbl, 12, COL_SPIRIT)
	_sel_queue_box.add_child(_sel_queue_lbl)

	_sel_queue_bar = _make_progress_bar(COL_GOLD_BRIGHT, COL_LACQUER_DEEP, 8.0, false)
	_sel_queue_box.add_child(_sel_queue_bar)

	_sel_desc_scroll = ScrollContainer.new()
	_sel_desc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sel_desc_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sel_pane.add_child(_sel_desc_scroll)

	_sel_desc_lbl = Label.new()
	_sel_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_desc_lbl.add_theme_font_size_override("font_size", 13)
	_sel_desc_lbl.add_theme_color_override("font_color", COL_IVORY)
	_sel_desc_lbl.add_theme_constant_override("line_spacing", 2)
	_sel_desc_scroll.add_child(_sel_desc_lbl)

	_sel_multi_box = VBoxContainer.new()
	_sel_multi_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sel_multi_box.add_theme_constant_override("separation", 5)
	_sel_multi_box.visible = false
	_sel_pane.add_child(_sel_multi_box)

	_sel_multi_summary = Label.new()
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
		{ "key": "bloom",   "hk": "5", "name": "Цветение", "cost": 40, "cd": 25, "icon": "icons/brush_bloom.png",   "ring": Color(1.0, 0.478, 0.659, 1.0), "fallback_desc": "Пробуждает лепестки сакуры и мгновенно исцеляет союзников." },
		{ "key": "thunder", "hk": "6", "name": "Гроза",    "cost": 65, "cd": 35, "icon": "icons/brush_thunder.png", "ring": Color(1.0, 0.839, 0.310, 1.0), "fallback_desc": "Обрушивает небесную грозу на врагов и постройки." },
		{ "key": "gale",    "hk": "7", "name": "Вихрь",    "cost": 50, "cd": 30, "icon": "icons/brush_gale.png",    "ring": Color(0.302, 0.878, 0.800, 1.0), "fallback_desc": "Ускоряет движение и темп атаки союзников потоком ветра." },
		{ "key": "sunrise", "hk": "V", "name": "Рассвет",  "cost": 75, "cd": 40, "icon": "__sunrise_sun_disc__",    "ring": Color(1.0, 0.722, 0.220, 1.0), "fallback_desc": "Рассвет Аматэрасу (日輪): открывает 20м тумана войны на 14с, лечит союзников +35 HP, снимает скрытность синоби и наносит 45 урона демонам." },
	]
	var enso_tex := JapaneseUiTheme.load_ui_tex("brush_medallion_ring.png")

	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var bkey: String = str(d["key"])
		var bcost: int = int(d["cost"])
		var bcd: int = int(d["cd"])
		var bdesc: String = str(d["fallback_desc"])
		for bm in world.brush_meta:
			if str(bm.get("key", "")) == bkey:
				bdesc = str(bm.get("description", bdesc))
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
		btn.tooltip_text = "%s · %d Духа · %dс КД [%s]\n%s" % [str(d["name"]), bcost, bcd, str(d["hk"]), bdesc]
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
		nl.text = str(d["name"])
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		JapaneseUiTheme.style_ui_bold_label(nl, 11, COL_HEADING)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_v.add_child(nl)

		var sl := Label.new()
		sl.text = "%d Духа" % bcost
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	_karma_scroll_card.custom_minimum_size = Vector2(1040.0, 680.0)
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
		var plaque := _make_karma_milestone_plaque(int(m["tier"]), str(m["title"]), str(m["sub"]), true)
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
		var plaque := _make_karma_milestone_plaque(int(m["tier"]), str(m["title"]), str(m["sub"]), false)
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


func _make_karma_milestone_plaque(tier: int, title: String, sub: String, is_kitsune: bool) -> Dictionary:
	# Bright warm cream/tinted parchment plaques with bold dark sumi ink (#1A130E) — ZERO dark-on-dark mud!
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var accent_ink: Color = JapaneseUiTheme.COL_INDIGO_INK if is_kitsune else JapaneseUiTheme.COL_CRIMSON_INK
	var idle_bg: Color = Color(0.955, 0.916, 0.835, 0.96) if is_kitsune else Color(0.955, 0.905, 0.875, 0.96)
	var idle_st := _make_lacquer_style(idle_bg, Color(0.58, 0.47, 0.32, 0.65), 7, 1, 10, 6)

	var next_bg: Color = Color(0.992, 0.968, 0.900, 1.0) if is_kitsune else Color(0.992, 0.935, 0.912, 1.0)
	var next_st := _make_lacquer_style(next_bg, accent_ink, 7, 2, 10, 6)

	var lit_bg: Color = Color(0.995, 0.945, 0.775, 1.0) if is_kitsune else Color(0.990, 0.875, 0.845, 1.0)
	var lit_st := _make_lacquer_style(lit_bg, accent_ink, 7, 2, 10, 6)
	p.add_theme_stylebox_override("panel", idle_st)

	var vb := VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.add_theme_constant_override("separation", 2)
	p.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	vb.add_child(top)

	var mark := Label.new()
	mark.text = str(tier)
	JapaneseUiTheme.style_ui_bold_label(mark, 15, accent_ink)
	top.add_child(mark)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.clip_text = false
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	JapaneseUiTheme.style_sumi_label(t_lbl, 14, JapaneseUiTheme.COL_SUMI_INK, true)
	top.add_child(t_lbl)

	var next_pill := PanelContainer.new()
	next_pill.visible = false
	next_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_pill.add_theme_stylebox_override("panel", _make_lacquer_style(accent_ink, accent_ink, 5, 1, 6, 1))
	top.add_child(next_pill)

	var next_lbl := Label.new()
	next_lbl.text = "ДАЛЕЕ"
	JapaneseUiTheme.style_ui_bold_label(next_lbl, 10, Color(1.0, 0.97, 0.90))
	next_pill.add_child(next_lbl)

	var chk := Label.new()
	chk.text = "✓"
	chk.visible = false
	JapaneseUiTheme.style_ui_bold_label(chk, 16, accent_ink)
	top.add_child(chk)

	var s_lbl := Label.new()
	s_lbl.text = sub
	s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	JapaneseUiTheme.style_sumi_label(s_lbl, 12, JapaneseUiTheme.COL_SUMI_SUB, false)
	vb.add_child(s_lbl)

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
	var align: float = clampf(float(lp.get("alignment", 0.0)), -500.0, 500.0)
	var k_val: float = clampf(float(lp.get("kitsune_karma", maxf(0.0, align))), 0.0, 500.0)
	var o_val: float = clampf(float(lp.get("oni_karma", maxf(0.0, -align))), 0.0, 500.0)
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
	_sandbox_toggle_btn = _make_compact_btn("Песочница ▸", "icons/age_sengoku.png", Vector2(168, 36), Color(0.16, 0.13, 0.08, 0.95), 14, true, false)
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
	_sandbox_panel.offset_left = -466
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
	var h_hint := Label.new()
	h_hint.text = "Спавн в центре экрана"
	h_hint.add_theme_font_size_override("font_size", 12)
	h_hint.add_theme_color_override("font_color", COL_MUTED)
	hdr.add_child(h_hint)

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

	_sandbox_batch_5_btn = _make_compact_btn("×5", "", Vector2(44, 32), COL_LACQUER_CARD, 13, false, false)
	_sandbox_batch_5_btn.tooltip_text = "Призывать сразу по 5 воинов"
	_sandbox_batch_5_btn.pressed.connect(func() -> void:
		_sandbox_batch_count = 5
		_refresh_sandbox_team_and_batch_buttons()
		_play_click()
	)
	team_row.add_child(_sandbox_batch_5_btn)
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

	_sandbox_ai_btn = _make_compact_btn("ИИ: Выкл", "", Vector2(0, 27), Color(0.14, 0.13, 0.19, 0.94), 11, false, false)
	_sandbox_ai_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sandbox_ai_btn.pressed.connect(func() -> void:
		_sandbox_ai_enabled = not _sandbox_ai_enabled
		_sandbox_ai_btn.text = "ИИ: Вкл" if _sandbox_ai_enabled else "ИИ: Выкл"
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
		var tb := _make_compact_btn(str(cat["name"]), "", Vector2(0, 26), COL_LACQUER_CARD, 11, ci == _sandbox_cat_idx, false)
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
	_sandbox_toggle_btn.text = "Песочница ▾" if _sandbox_expanded else "Песочница ▸"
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
	for raw_k in keys:
		var ukey: String = str(raw_k)
		var umeta := _find_unit_meta_by_key(ukey)
		var uname: String = str(umeta.get("name", ukey))
		var uicon: String = str(umeta.get("icon_path", "icons/unit_samurai.png"))
		var stat_sub: String = "HP %d · АТК %.0f" % [int(umeta.get("hp", 0)), float(umeta.get("attack", 0))]
		var accent := Color(0.18, 0.09, 0.11, 0.94) if _sandbox_cat_idx == 3 else (Color(0.19, 0.14, 0.08, 0.94) if _sandbox_cat_idx == 2 else COL_LACQUER_CARD)
		var btn := _make_cmd_tile(uname, stat_sub, uicon, Vector2(204, 64), accent, false, false, COL_MUTED)
		btn.tooltip_text = "%s\n%s\n%s" % [uname, stat_sub, str(umeta.get("description", ""))]
		var cap_ukey: String = ukey
		btn.pressed.connect(func() -> void:
			_sandbox_spawn_unit(cap_ukey)
		)
		_sandbox_unit_grid.add_child(btn)


func _sandbox_spawn_unit(ukey: String) -> void:
	if world == null or world.sim_bridge == null or cam_input == null:
		return
	var fx: float = cam_input.target_focus.x
	var fz: float = cam_input.target_focus.z
	if world.sim_bridge.has_method("CmdSandboxSpawnUnit"):
		var count: int = maxi(1, _sandbox_batch_count)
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

	_quest_banner = PanelContainer.new()
	_quest_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_banner.offset_left = -346
	_quest_banner.offset_right = -12
	_quest_banner.offset_top = 72
	_quest_banner.custom_minimum_size = Vector2(320.0, 0.0)
	_quest_banner.visible = false
	_quest_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_banner.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER, COL_GOLD_LINE, 7, 1, 12, 8))
	_root.add_child(_quest_banner)

	_quest_lbl = Label.new()
	_quest_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_lbl.add_theme_font_size_override("font_size", 13)
	_quest_lbl.add_theme_color_override("font_color", COL_IVORY)
	_quest_banner.add_child(_quest_lbl)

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
	_victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_title.add_theme_font_size_override("font_size", 30)
	_victory_title.add_theme_color_override("font_color", JapaneseUiTheme.COL_VERMILION)
	head.add_child(_victory_title)

	head.add_child(JapaneseUiTheme.make_hanko_stamp(Vector2(50.0, 50.0), 7.0))

	vb.add_child(JapaneseUiTheme.make_brush_divider(10.0, Color(0.76, 0.44, 0.18, 0.92)))

	_victory_subtitle = Label.new()
	_victory_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_victory_subtitle.visible = false
	JapaneseUiTheme.style_sumi_label(_victory_subtitle, 16, JapaneseUiTheme.COL_AMBER_INK, true)
	vb.add_child(_victory_subtitle)

	_victory_stats = Label.new()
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
		_btn_pause.text = "Пуск" if is_paused_sim else "Пауза"

	var lp := world.get_local_player_dict()
	if not lp.is_empty():
		_lbl_wood.text = str(int(lp.get("wood", 0)))
		_lbl_food.text = str(int(lp.get("food", 0)))
		_lbl_gold.text = str(int(lp.get("gold", 0)))
		_lbl_stone.text = str(int(lp.get("stone", 0)))
		_lbl_pop.text = "%d/%d" % [int(lp.get("pop", 0)), int(lp.get("pop_cap", 0))]
		var spirit_v: float = float(lp.get("spirit", 0.0))
		var max_spirit_v: float = maxf(1.0, float(lp.get("max_spirit", 150.0)))
		_lbl_spirit.text = "%d/%d" % [int(spirit_v), int(max_spirit_v)]

		var age: int = clampi(int(lp.get("age", 1)), 1, 4)
		var am: Dictionary = AGE_META[age]
		_lbl_era.text = "%s · %s %s" % [am["roman"], am["kanji"], am["name"]]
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
		var max_cds := [25.0, 35.0, 30.0, 40.0]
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
				_brush_status_lbls[i].text = "%.0f Духа" % costs[i]
				_brush_status_lbls[i].add_theme_color_override("font_color", Color(0.92, 0.48, 0.44))
			elif is_armed:
				_brush_status_lbls[i].text = "Готова"
				_brush_status_lbls[i].add_theme_color_override("font_color", COL_GOLD_BRIGHT)
			else:
				_brush_status_lbls[i].text = ("Свободно" if free_brush else "%.0f Духа" % costs[i])
				_brush_status_lbls[i].add_theme_color_override("font_color", COL_SPIRIT)

		# Top-Bar Sacred Torii Counter & 180s Ascension Countdown Pill
		_refresh_sacred_torii_pill(hud_st, snap)

		# Victory / Defeat check (with Sacred Ascension subtitle!)
		var winner: int = int(snap.get("winner", -1))
		if winner >= 0 and not _victory_overlay.visible:
			_victory_overlay.visible = true
			var won: bool = (winner == world.local_team)
			var v_reason: String = str(hud_st.get("victory_reason", "")).strip_edges().to_lower()
			if v_reason.is_empty():
				v_reason = str(snap.get("victory_reason", "")).strip_edges().to_lower()
			var is_sacred_win: bool = (v_reason == "sacred")
			_victory_title.text = "ПОБЕДА КЛАНА · 勝利!" if won else "ПОРАЖЕНИЕ · 敗北"
			_victory_title.add_theme_color_override("font_color", Color(0.68, 0.44, 0.08) if won else JapaneseUiTheme.COL_VERMILION)
			if _victory_subtitle != null:
				if is_sacred_win:
					_victory_subtitle.visible = true
					_victory_subtitle.text = "Божественное Вознесение — все 3 Священных Тории под защитой Ками!"
				else:
					_victory_subtitle.visible = false
			_victory_stats.text = "Повержено врагов: %d  |  Потери: %d  |  Время: %s" % [
				int(lp.get("kills", 0)), int(lp.get("losses", 0)), _lbl_timer.text
			]
			if _calligraphy_banner != null:
				var banner_sub: String = "Божественное Вознесение · 3 Священных Тории" if is_sacred_win else ("Слава векам Сэнгоку" if won else "Клан пал в битве")
				_calligraphy_banner.show_callout(
					"昇天" if (is_sacred_win and won) else ("勝利" if won else "敗北"),
					"ПОБЕДА КЛАНА!" if won else "ПОРАЖЕНИЕ",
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

	# Quest / Dialog banner
	var dtitle: String = str(snap.get("dialog_title", ""))
	var dtext: String = str(snap.get("dialog_text", ""))
	if not dtitle.is_empty():
		_quest_banner.visible = true
		_quest_lbl.text = "%s\n%s" % [dtitle, dtext]
	else:
		_quest_banner.visible = false

	# Live idle-dock macro counters if visible
	if _cmd_signature == "empty":
		_update_idle_macro_counts()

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
		p.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER_DEEP, COL_GOLD_SOFT, 5, 1, 5, 2))
		var l := Label.new()
		l.text = "%s %s" % [str(d["k"]), str(d["v"])]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 10)
		l.add_theme_color_override("font_color", d.get("col", COL_IVORY) as Color)
		p.add_child(l)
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
			_sel_name_lbl.text = str(meta.get("name", "Воин"))
			_sel_role_lbl.text = _get_unit_role_badge(kind, meta, team)
			_set_hp_bar_live(float(rec.get("hp", 0.0)), float(rec.get("max_hp", 1.0)))

			var is_ally: bool = (team == world.local_team)
			var is_altar_hero: bool = is_ally and (kind in [15, 16, 17] or bool(meta.get("is_hero", false)))
			_sel_mana_wrap.visible = is_altar_hero
			if is_altar_hero:
				_active_hero_id = uid

			var atk_v: float = float(meta.get("attack", 0.0))
			var ma_v: float = float(meta.get("melee_armor", 0.0))
			var pa_v: float = float(meta.get("pierce_armor", 0.0))
			var rng_v: float = float(meta.get("range", 1.0))
			var spd_v: float = float(meta.get("move_speed", 4.0))
			var upills_sig: String = "u_%d_%d_%.0f" % [uid, kind, atk_v]
			if force_rebuild_cmds or _last_pills_sig != upills_sig:
				_last_pills_sig = upills_sig
				_set_stat_pills([
					{ "k": "АТК", "v": "%.0f" % atk_v, "col": Color(0.98, 0.74, 0.44) },
					{ "k": "БРН", "v": "%.0f/%.0f" % [ma_v, pa_v], "col": Color(0.75, 0.85, 0.96) },
					{ "k": "ДАЛ", "v": "%.1f" % rng_v, "col": Color(0.84, 0.90, 0.72) },
					{ "k": "СКР", "v": "%.1f" % spd_v, "col": COL_SPIRIT },
				])

			_sel_queue_box.visible = false
			_sel_multi_box.visible = false
			_sel_desc_scroll.visible = true
			var desc: String = str(meta.get("description", "")).strip_edges()
			_sel_desc_lbl.text = desc if not desc.is_empty() else "Воин эпохи Сэнгоку, верный знамени своего клана."

			var sig: String
			if not is_ally:
				sig = "enemy_unit_%d" % kind
			elif kind == 0:
				sig = "vill_cat%d_a%d_o%d" % [_build_cat_idx, cur_age, oni_unlocked]
			elif is_altar_hero:
				sig = "hero_%d_%d_s%d_m0" % [uid, kind, sunmo_flag]
			else:
				var has_st: int = 1 if kind in [5, 13] else 0
				sig = "mil_st%d_sm%d_m0" % [has_st, sunmo_flag]

			_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, rec)

			if is_altar_hero:
				_update_hero_skill_bar_live(uid, meta)
			if is_ally and kind != 0:
				_update_stance_formation_highlights(uid, rec)
			return

	# --- Case 2: Multiple Units Selected ---
	elif uids.size() > 1:
		var lead_uid: int = uids[0]
		var lead_rec := world.get_unit_record(lead_uid)
		var lead_kind: int = int(lead_rec.get("kind", 0))
		var lead_meta: Dictionary = world.units_meta[lead_kind] if lead_kind >= 0 and lead_kind < world.units_meta.size() else {}
		var ptex := _load_icon(str(lead_meta.get("icon_path", "icons/unit_samurai.png")))
		if ptex != null:
			_sel_portrait.texture = ptex
		_sel_name_lbl.text = "Отряд: %d воинов" % uids.size()
		_sel_role_lbl.text = "Клик по портрету — выделить бойца"
		_sel_hp_wrap.visible = false
		_sel_mana_wrap.visible = false
		_sel_pills_row.visible = false
		_sel_queue_box.visible = false
		_sel_desc_scroll.visible = false
		_sel_multi_box.visible = true

		var has_villager: bool = false
		var has_military: bool = false
		var has_stealth: bool = false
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
			var m: Dictionary = world.units_meta[k] if k >= 0 and k < world.units_meta.size() else {}
			var nm: String = str(m.get("name", "Воин"))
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
			sig = "mmil_v%d_st%d_sm%d_m1" % [1 if has_villager else 0, 1 if has_stealth else 0, sunmo_flag]

		_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, lead_rec)
		if not has_villager or _mixed_show_orders:
			_update_stance_formation_highlights(lead_uid, lead_rec)
		return

	# --- Case 3: Building Selected ---
	elif bid >= 0:
		var rec := world.get_building_record(bid)
		if not rec.is_empty():
			var bkind: int = int(rec.get("kind", 0))
			var team: int = int(rec.get("team", -1))
			var bmeta: Dictionary = world.buildings_meta[bkind] if bkind >= 0 and bkind < world.buildings_meta.size() else {}
			var ptex := _load_icon(str(bmeta.get("icon_path", "icons/bldg_jp_tc.png")))
			if ptex != null:
				_sel_portrait.texture = ptex
			_sel_name_lbl.text = str(bmeta.get("name", "Постройка"))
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
				pills.append({ "k": "РИС", "v": "%d / %d" % [farm_rem, farm_max], "col": f_col })
			else:
				pills.append({ "k": "ГАР", "v": str(gar), "col": Color(0.76, 0.88, 0.98) })
			if pop_prov > 0:
				pills.append({ "k": "ЛЮДИ", "v": "+%d" % pop_prov, "col": Color(0.72, 0.94, 0.62) })
			var b_age: int = clampi(int(bmeta.get("age_req", 1)), 1, 4)
			pills.append({ "k": "ЭП", "v": str(AGE_META[b_age]["roman"]), "col": COL_GOLD_BRIGHT })
			var bpills_sig: String = "b_%d_%d_%d_%d_%d" % [bid, gar, pop_prov, farm_rem, farm_max]
			if force_rebuild_cmds or _last_pills_sig != bpills_sig:
				_last_pills_sig = bpills_sig
				_set_stat_pills(pills)

			var qcount: int = int(qinfo.get("queue_count", 0))
			if qcount > 0:
				_sel_queue_box.visible = true
				_sel_queue_lbl.text = "В очереди: %d" % qcount
				_sel_queue_bar.max_value = maxf(0.1, float(qinfo.get("total", 1.0)))
				_sel_queue_bar.value = float(qinfo.get("progress", 0.0))
			elif is_farm and farm_rem >= 0 and (int(rec.get("flags", 0)) & 1) != 0:
				_sel_queue_box.visible = true
				_sel_queue_lbl.text = "Запас риса: %d / %d" % [farm_rem, farm_max]
				_sel_queue_bar.max_value = float(farm_max)
				_sel_queue_bar.value = float(farm_rem)
			else:
				_sel_queue_box.visible = false

			_sel_multi_box.visible = false
			_sel_desc_scroll.visible = true
			var bdesc: String = str(bmeta.get("description", "")).strip_edges()
			_sel_desc_lbl.text = bdesc if not bdesc.is_empty() else "Укрепление и хозяйственная постройка клана Сэнгоку."

			var gate_locked: int = 1 if (int(rec.get("flags", 0)) & 4) != 0 else 0
			var sig: String = "bldg_%d_%d_t%d_a%d_gl%d" % [bid, bkind, team, cur_age, gate_locked]
			_rebuild_command_deck_if_needed(sig, force_rebuild_cmds, lp, rec)
			return

	# --- Case 4: Idle (No Selection — Clan Crest, Full Motto & Real RTS Macro Tools) ---
	var civ_key: String = str(lp.get("civ", "oda"))
	var cmeta := _find_civ_meta_by_key(civ_key)
	var ctex := _load_icon(str(cmeta.get("banner_icon", "icons/civ_oda.png")))
	if ctex != null:
		_sel_portrait.texture = ctex
	var cname: String = str(cmeta.get("name", "Клан Сэнгоку"))
	var ckanji: String = str(cmeta.get("kanji", "戦国"))
	_sel_name_lbl.text = "%s · %s" % [cname, ckanji]
	_sel_role_lbl.text = str(cmeta.get("subtitle", "Ками но Куни"))
	_sel_hp_wrap.visible = false
	_sel_mana_wrap.visible = false
	_sel_pills_row.visible = false
	_sel_queue_box.visible = false
	_sel_multi_box.visible = false
	_sel_desc_scroll.visible = true
	var cdesc: String = str(cmeta.get("description", "")).strip_edges()
	_sel_desc_lbl.text = cdesc if not cdesc.is_empty() else "ЛКМ / рамка — выбор отряда · ПКМ — приказ · [K] — Свиток Кармы."
	_rebuild_command_deck_if_needed("empty", force_rebuild_cmds, lp, {})


func _make_multi_unit_badge(uid: int, meta: Dictionary, hp_ratio: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(54.0, 54.0)
	b.tooltip_text = "%s · %d%% HP\nКлик — выбрать бойца" % [str(meta.get("name", "Воин")), int(round(hp_ratio * 100.0))]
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
	_hero_skill_btns.clear()
	_hero_skill_title_lbls.clear()
	_hero_skill_cd_lbls.clear()
	_hero_skill_icon_rects.clear()
	_hero_skill_sweeps.clear()
	_stance_btns.clear()
	_formation_btns.clear()
	_idle_vill_sub_lbl = null
	_army_sub_lbl = null
	_active_train_keys.clear()
	_active_train_bid = -1

	if sig.begins_with("vill_") or sig.begins_with("mvill_"):
		var has_mil: bool = sig.begins_with("mvill_1_")
		_build_cmd_construction_deck(lp, has_mil)
	elif sig.begins_with("hero_"):
		_build_cmd_military_deck(lp, true, false, false, false)
	elif sig.begins_with("mil_") or sig.begins_with("mmil_"):
		var has_st: bool = sig.contains("_st1_")
		var has_vill_back: bool = sig.begins_with("mmil_v1_")
		var is_multi: bool = sig.ends_with("_m1")
		_build_cmd_military_deck(lp, false, has_st, has_vill_back, is_multi)
	elif sig.begins_with("bldg_"):
		_build_cmd_building_deck(lp, rec)
	elif sig.begins_with("enemy_unit_"):
		_build_cmd_enemy_notice("ВРАЖЕСКИЙ ОТРЯД", "Выберите своих воинов и нажмите ПКМ по цели для атаки.")
	else:
		_build_cmd_idle_macro_deck()


func _build_cmd_construction_deck(lp: Dictionary, has_mixed_military: bool) -> void:
	var cur_age: int = int(lp.get("age", 1))
	var alignment: float = float(lp.get("alignment", 0.0))
	var is_training: bool = _is_training_mode()

	# Row 1: Clean 4-category segmented tabs (generous min widths so tabs NEVER collapse!)
	var seg_frame := PanelContainer.new()
	seg_frame.add_theme_stylebox_override("panel", _make_lacquer_style(COL_LACQUER_DEEP, COL_GOLD_SOFT, 7, 1, 3, 3))
	_cmd_host.add_child(seg_frame)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 4)
	seg_frame.add_child(top_bar)

	for ci in range(BUILD_CATEGORIES.size()):
		var cat: Dictionary = BUILD_CATEGORIES[ci]
		var active: bool = (ci == _build_cat_idx)
		var tb := _make_compact_btn(str(cat["name"]), "", Vector2(96, 26), COL_LACQUER_CARD, 11, active, false)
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
		var ob := _make_compact_btn("Отряд →", "", Vector2(78, 26), Color(0.16, 0.12, 0.22, 0.94), 11, false, false)
		ob.pressed.connect(func() -> void:
			_mixed_show_orders = true
			_refresh_selection_and_commands(true)
			_play_click()
		)
		top_bar.add_child(ob)

	# Row 2: Quick top utility row (Стоп [X], Ремонт + crisp hint)
	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 6)
	_cmd_host.add_child(util_row)

	var stop_b := _make_compact_btn("Стоп [X]", "", Vector2(78, 23), COL_LACQUER_CARD, 10, false, false)
	stop_b.tooltip_text = "Остановить крестьян [X]"
	stop_b.pressed.connect(func() -> void:
		_issue_stop_command()
		_play_click()
	)
	util_row.add_child(stop_b)

	var rep_b := _make_compact_btn("Ремонт", "", Vector2(74, 23), Color(0.11, 0.17, 0.13, 0.94), 10, false, false)
	rep_b.tooltip_text = "Отправить крестьян чинить ближайшую повреждённую постройку (или ПКМ по зданию)"
	rep_b.pressed.connect(func() -> void:
		_issue_nearest_repair_command()
		_play_click()
	)
	util_row.add_child(rep_b)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	util_row.add_child(sp)

	var hint := Label.new()
	hint.text = "[Space] — поворот · ПКМ — отмена"
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", COL_MUTED)
	util_row.add_child(hint)

	# Row 3: Construction cards with colored cost dots/pills & 2-line wrapped names (ZERO '...'!)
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
	grid.columns = 4 if items.size() >= 7 else 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	center_wrap.add_child(grid)

	for it in items:
		var actual_key: String = str(it["key"])
		var bmeta: Dictionary = it["meta"]
		var bname: String = str(bmeta.get("name", actual_key))
		var age_req: int = int(bmeta.get("age_req", 1))
		var oni_req: float = float(bmeta.get("required_oni_karma", 0.0))
		var locked_oni: bool = (not is_training) and (oni_req > 0.0 and (-alignment) < oni_req)
		var locked_age: bool = (not is_training) and (cur_age < age_req)
		var locked: bool = locked_oni or locked_age

		var lock_txt: String = ""
		if locked_oni:
			lock_txt = "Они ≥ %.0f" % oni_req
		elif locked_age:
			var r_age: int = clampi(age_req, 1, 4)
			lock_txt = "Эпоха %s" % str(AGE_META[r_age]["roman"])

		var accent := Color(0.22, 0.09, 0.11, 0.94) if oni_req > 0.0 else COL_LACQUER_CARD
		var card_min := Vector2(132.0, 62.0) if grid.columns == 4 else Vector2(174.0, 62.0)
		var tile := _make_cmd_tile(bname, lock_txt, str(bmeta.get("icon_path", "")), card_min, accent, locked, false, COL_MUTED, bmeta, false)
		tile.tooltip_text = "%s\nСтоимость: %s\n%s" % [bname, _format_cost_tooltip(bmeta), str(bmeta.get("description", ""))]
		var cap_bk: String = actual_key
		var cap_rad: float = float(bmeta.get("radius", 2.5))
		tile.pressed.connect(func() -> void:
			_cancel_hud_target_mode()
			cam_input.start_build_mode(cap_bk, cap_rad)
			_play_click()
		)
		grid.add_child(tile)


func _build_cmd_military_deck(lp: Dictionary, is_hero: bool, has_stealth: bool, has_villager_tab: bool, show_formations: bool) -> void:
	var row_h: float = 34.0 if is_hero else (40.0 if show_formations else 46.0)

	# Hero Skills Row ([1] [2] [3] [4]) with cooldown sweep & mana cost badges
	if is_hero:
		var skill_row := HBoxContainer.new()
		skill_row.add_theme_constant_override("separation", 6)
		_cmd_host.add_child(skill_row)

		for si in range(4):
			var is_ult: bool = (si == 3)
			var accent := Color(0.22, 0.10, 0.12, 0.95) if is_ult else Color(0.10, 0.11, 0.16, 0.95)
			var sb := Button.new()
			sb.custom_minimum_size = Vector2(0.0, 66.0)
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_apply_button_styles(sb, accent, COL_GOLD_LINE if is_ult else COL_GOLD_SOFT, 6, 1, 5, 4)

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
			shb.offset_left = 6
			shb.offset_right = -6
			shb.offset_top = 4
			shb.offset_bottom = -4
			shb.add_theme_constant_override("separation", 6)
			shb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sb.add_child(shb)

			var sbadge := _make_ink_icon_badge("", 40.0, 34.0, COL_GOLD_LINE if is_ult else COL_GOLD_SOFT, false)
			shb.add_child(sbadge["frame"])
			var sic := sbadge["icon"] as TextureRect

			var svb := VBoxContainer.new()
			svb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			svb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			svb.add_theme_constant_override("separation", 2)
			svb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shb.add_child(svb)

			var stl := Label.new()
			stl.text = "Навык %d" % (si + 1)
			stl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			stl.clip_text = false
			stl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			JapaneseUiTheme.style_ui_bold_label(stl, 13, COL_GOLD_BRIGHT if is_ult else COL_HEADING)
			stl.add_theme_constant_override("line_spacing", -1)
			stl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			svb.add_child(stl)

			var scd := Label.new()
			scd.text = "Готово"
			JapaneseUiTheme.style_ui_bold_label(scd, 11, COL_SPIRIT)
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
			JapaneseUiTheme.style_ui_bold_label(shk, 11, COL_GOLD_BRIGHT)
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

	# Compact Tactical Header + Optional Special Ability Pills (so main Orders row never crowds!)
	var show_sunmo: bool = bool(lp.get("sunmo_unlocked", false)) or _is_training_mode()
	var top_hdr := HBoxContainer.new()
	top_hdr.add_theme_constant_override("separation", 6)
	_cmd_host.add_child(top_hdr)

	var hdr_lbl := Label.new()
	hdr_lbl.text = "УМЕНИЯ ГЕРОЯ И ТАКТИКА" if is_hero else ("ТАКТИКА ОТРЯДА" if show_formations else "ПРИКАЗЫ И СТОЙКА")
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr_lbl.add_theme_font_size_override("font_size", 10)
	hdr_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	top_hdr.add_child(hdr_lbl)

	if has_stealth:
		var st_btn := _make_compact_btn("Скрытность", "", Vector2(92, 23), Color(0.20, 0.11, 0.28, 0.94), 10, false, false)
		st_btn.tooltip_text = "Активировать скрытность Синоби / Дзёнина Ига"
		st_btn.pressed.connect(func() -> void:
			_cmd_activate_stealth(world.selected_unit_ids)
			_play_click()
		)
		top_hdr.add_child(st_btn)

	if show_sunmo:
		var sm_btn := _make_compact_btn("Дар Суньмо", "", Vector2(92, 23), Color(0.09, 0.22, 0.22, 0.94), 10, false, false)
		sm_btn.tooltip_text = "Призвать Щит Суньмо: 30 секунд священного перемирия"
		sm_btn.pressed.connect(func() -> void:
			_cmd_cast_sunmo_gift()
			_play_click()
		)
		top_hdr.add_child(sm_btn)

	if has_villager_tab:
		var vb_btn := _make_compact_btn("← Стройка", "", Vector2(82, 23), COL_LACQUER_CARD, 10, false, false)
		vb_btn.pressed.connect(func() -> void:
			_mixed_show_orders = false
			_refresh_selection_and_commands(true)
			_play_click()
		)
		top_hdr.add_child(vb_btn)

	var rows_wrap := VBoxContainer.new()
	rows_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	rows_wrap.add_theme_constant_override("separation", 6 if is_hero else 8)
	_cmd_host.add_child(rows_wrap)

	# Row 1: ПРИКАЗЫ — Атака в движении [F], Патруль [P], Стоп [X], Держать [Z] (ZERO clipping, ZERO WASD/QE conflicts!)
	var r_orders := _make_labeled_cmd_row(rows_wrap, "ПРИКАЗЫ")

	var atk_btn := _make_compact_btn("Атака в движении [F]", "", Vector2(158, row_h), COL_VERMILION_BG, 11, false, false)
	atk_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atk_btn.size_flags_stretch_ratio = 1.65
	atk_btn.tooltip_text = "Идти к указанной точке, атакуя всех врагов по пути [F]"
	atk_btn.pressed.connect(func() -> void:
		_start_attack_move_mode()
		_play_click()
	)
	r_orders.add_child(atk_btn)

	var pat_btn := _make_compact_btn("Патруль [P]", "", Vector2(92, row_h), Color(0.14, 0.14, 0.19, 0.94), 11, false, false)
	pat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pat_btn.size_flags_stretch_ratio = 1.0
	pat_btn.tooltip_text = "Патрулировать маршрут между текущей и указанной точкой [P]"
	pat_btn.pressed.connect(func() -> void:
		_start_patrol_mode()
		_play_click()
	)
	r_orders.add_child(pat_btn)

	var stop_btn := _make_compact_btn("Стоп [X]", "", Vector2(76, row_h), COL_LACQUER_CARD, 11, false, false)
	stop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stop_btn.size_flags_stretch_ratio = 0.88
	stop_btn.tooltip_text = "Остановить отряд на месте [X]"
	stop_btn.pressed.connect(func() -> void:
		_issue_stop_command()
		_play_click()
	)
	r_orders.add_child(stop_btn)

	var hold_btn := _make_compact_btn("Держать [Z]", "", Vector2(94, row_h), Color(0.16, 0.13, 0.09, 0.94), 11, false, false)
	hold_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hold_btn.size_flags_stretch_ratio = 1.05
	hold_btn.tooltip_text = "Удерживать позицию: остановиться и не преследовать врага [Z]"
	hold_btn.pressed.connect(func() -> void:
		_issue_hold_position_command()
		_play_click()
	)
	r_orders.add_child(hold_btn)

	# Row 2: СТОЙКИ — Агрессивная, Защитная, Стоять на месте (burnished gold active highlight!)
	var r_stance := _make_labeled_cmd_row(rows_wrap, "СТОЙКИ")
	var stance_specs := [
		{ "idx": 0, "key": "aggressive",   "label": "Агрессивная",     "tip": "Свободно преследовать и атаковать врагов" },
		{ "idx": 1, "key": "defensive",    "label": "Защитная",        "tip": "Контратаковать поблизости и возвращаться на позицию" },
		{ "idx": 2, "key": "stand_ground", "label": "Стоять на месте", "tip": "Не сходить с места, атаковать только в радиусе" },
	]
	for st_sp in stance_specs:
		var sidx: int = int(st_sp["idx"])
		var skey: String = str(st_sp["key"])
		var b := _make_compact_btn(str(st_sp["label"]), "", Vector2(0, row_h), COL_LACQUER_CARD, 11, false, false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = str(st_sp["tip"])
		var cap_sidx: int = sidx
		var cap_skey: String = skey
		b.pressed.connect(func() -> void:
			_cmd_set_stance(world.selected_unit_ids, cap_skey)
			for u in world.selected_unit_ids:
				_local_unit_stance[u] = cap_sidx
			_apply_active_row_highlight(_stance_btns, cap_sidx)
			_play_click()
		)
		r_stance.add_child(b)
		_stance_btns.append(b)

	# Row 3: ПОСТРОЕНИЯ — automatically hidden when only 1 unit is selected!
	if show_formations:
		var r_form := _make_labeled_cmd_row(rows_wrap, "ПОСТРОЕНИЯ")
		var form_specs := [
			{ "idx": 0, "key": "line",      "label": "Шеренга",   "tip": "Широкий фронт для залпа и натиска" },
			{ "idx": 1, "key": "box",       "label": "Каре",      "tip": "Плотная круговая оборона" },
			{ "idx": 2, "key": "staggered", "label": "Рассыпной", "tip": "Рассредоточенный строй против сплеш-урона" },
		]
		for fm_sp in form_specs:
			var fidx: int = int(fm_sp["idx"])
			var fkey: String = str(fm_sp["key"])
			var b := _make_compact_btn(str(fm_sp["label"]), "", Vector2(0, row_h), COL_LACQUER_CARD, 11, false, false)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.tooltip_text = str(fm_sp["tip"])
			var cap_fidx: int = fidx
			var cap_fkey: String = fkey
			b.pressed.connect(func() -> void:
				_cmd_set_formation(world.selected_unit_ids, cap_fkey)
				for u in world.selected_unit_ids:
					_local_unit_formation[u] = cap_fidx
				_apply_active_row_highlight(_formation_btns, cap_fidx)
				_play_click()
			)
			r_form.add_child(b)
			_formation_btns.append(b)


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
		var is_act: bool = (i == active_idx)
		_apply_button_styles(btns[i], COL_LACQUER_CARD, COL_GOLD_SOFT, 6, 1, 8, 4, is_act)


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
		var short_nm: String = str(sk.get("short_label", sk.get("name", "Навык")))
		_hero_skill_title_lbls[i].text = short_nm
		btn.tooltip_text = "%s · %s [%d]\nМана: %.0f | Перезарядка: %.0f сек\n%s" % [
			str(sk.get("name", "")), str(sk.get("kanji", "")), i + 1, mcost, max_cd, str(sk.get("desc", ""))
		]
		var tex := _load_icon(str(sk.get("icon_path", "")))
		if tex != null:
			_hero_skill_icon_rects[i].texture = tex

		var no_mana: bool = mana < mcost
		var on_cd: bool = cd_v > 0.1
		var is_targeting: bool = (active_target_slot == i) and not on_cd and not no_mana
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

	# Quick top bar for Rally Point / Garrison / Gate / Altar actions
	var has_rally: bool = not visible_units.is_empty()
	var has_garrison: bool = (bkind in [0, 6, 7, 8, 10, 12, 15, 17])
	if has_rally or has_garrison or bkind in [0, 14, 16]:
		var ctrl_bar := HBoxContainer.new()
		ctrl_bar.add_theme_constant_override("separation", 6)
		_cmd_host.add_child(ctrl_bar)

		if has_rally:
			var r_btn := _make_compact_btn("Точка сбора [R]", "", Vector2(114, 24), COL_LACQUER_CARD, 10, false, false)
			r_btn.tooltip_text = "Указать точку сбора для обученных отрядов [R]"
			r_btn.pressed.connect(func() -> void:
				_start_rally_point_mode(bid)
				_play_click()
			)
			ctrl_bar.add_child(r_btn)

		if has_garrison:
			var ug_btn := _make_compact_btn("Выпустить гарнизон", "", Vector2(132, 24), COL_LACQUER_CARD, 10, false, false)
			ug_btn.tooltip_text = "Выпустить укрытые в постройке отряды"
			ug_btn.pressed.connect(func() -> void:
				_cmd_ungarrison(bid)
				_play_click()
			)
			ctrl_bar.add_child(ug_btn)

		if bkind == 0:
			var gd_btn := _make_compact_btn("Ополчение", "", Vector2(88, 24), COL_VERMILION_BG, 10, false, false)
			gd_btn.tooltip_text = "Созвать экстренную стражу усадьбы для обороны!"
			gd_btn.pressed.connect(func() -> void:
				_cmd_call_town_guards(bid)
				_play_click()
			)
			ctrl_bar.add_child(gd_btn)

		if bkind == 14:
			var is_locked: bool = (int(rec.get("flags", 0)) & 4) != 0
			var lk_btn := _make_compact_btn("Открыть ворота" if is_locked else "Запереть ворота", "", Vector2(128, 24), COL_VERMILION_BG if is_locked else COL_LACQUER_CARD, 10, is_locked, false)
			lk_btn.pressed.connect(func() -> void:
				_cmd_toggle_gate_lock(bid)
				_play_click()
			)
			ctrl_bar.add_child(lk_btn)

		if bkind == 16:
			var pr_btn := _make_compact_btn("Молитва (+Кицунэ)", "", Vector2(132, 24), Color(0.24, 0.18, 0.07, 0.95), 10, false, false)
			pr_btn.tooltip_text = "Молитва Богине Кицунэ (+24..+30 Кармы Света и Дух Ками)"
			pr_btn.pressed.connect(func() -> void:
				_cmd_pray_altar(bid)
				_play_click()
			)
			ctrl_bar.add_child(pr_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cmd_host.add_child(scroll)

	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 7)
	scroll.add_child(stack)

	# --- Section 1: ОБУЧЕНИЕ (Trainable Units with colored cost pills, pop & hotkeys [1..4]) ---
	if not visible_units.is_empty():
		var t_hdr := Label.new()
		t_hdr.text = "ОБУЧЕНИЕ"
		t_hdr.add_theme_font_size_override("font_size", 10)
		t_hdr.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		stack.add_child(t_hdr)

		var u_grid := GridContainer.new()
		u_grid.columns = 4 if visible_units.size() >= 4 else maxi(2, visible_units.size())
		u_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		u_grid.add_theme_constant_override("h_separation", 8)
		u_grid.add_theme_constant_override("v_separation", 6)
		stack.add_child(u_grid)

		_active_train_bid = bid
		for ui in range(visible_units.size()):
			var entry: Dictionary = visible_units[ui]
			var ukey: String = str(entry["key"])
			var umeta: Dictionary = entry["meta"]
			var uname: String = str(umeta.get("name", ukey))
			var age_req: int = int(umeta.get("age_req", 1))
			var locked: bool = (not is_training) and (cur_age < age_req)
			var lock_txt: String = "Эпоха %s" % str(AGE_META[clampi(age_req, 1, 4)]["roman"]) if locked else ""
			var hk: String = "[%d]" % (ui + 1) if ui < 4 else ""
			if ui < 4:
				_active_train_keys.append(ukey)

			var ubtn := _make_cmd_tile(uname, lock_txt, str(umeta.get("icon_path", "")), Vector2(174, 56), Color(0.09, 0.14, 0.13, 0.94), locked, false, COL_MUTED, umeta, true, hk)
			ubtn.tooltip_text = "%s (Эпоха %d · Население %d)\nСтоимость: %s\n%s" % [
				uname, age_req, int(umeta.get("pop_cost", 1)), _format_cost_tooltip(umeta), str(umeta.get("description", ""))
			]
			var cap_uk: String = ukey
			ubtn.pressed.connect(func() -> void:
				_cmd_train(bid, cap_uk)
				_play_click()
			)
			u_grid.add_child(ubtn)

	# --- Section 2: ТЕХНОЛОГИИ / ЭПОХА (and Market Trade) ---
	var tech_list: Array = bmeta.get("researchable_techs", [])
	var has_age_up: bool = (bkind == 0 and cur_age < 4)
	var is_market: bool = (bkind == 11)
	if has_age_up or is_market or not tech_list.is_empty():
		var a_hdr := Label.new()
		a_hdr.text = "ТЕХНОЛОГИИ И ЭПОХА" if has_age_up else ("ТОРГОВЛЯ И ТЕХНОЛОГИИ" if is_market else "ТЕХНОЛОГИИ")
		a_hdr.add_theme_font_size_override("font_size", 10)
		a_hdr.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		stack.add_child(a_hdr)

		var a_grid := GridContainer.new()
		a_grid.columns = 4 if (tech_list.size() + (1 if has_age_up else 0) + (6 if is_market else 0)) >= 4 else 3
		a_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a_grid.add_theme_constant_override("h_separation", 8)
		a_grid.add_theme_constant_override("v_separation", 6)
		stack.add_child(a_grid)

		if has_age_up:
			var next_age: int = cur_age + 1
			var age_btn := _make_cmd_tile(
				"Эпоха %s · %s" % [str(AGE_META[next_age]["roman"]), str(AGE_META[next_age]["name"])],
				"Переход в новую эпоху",
				str(AGE_META[next_age]["icon"]),
				Vector2(174, 56),
				Color(0.24, 0.18, 0.07, 0.95),
				false,
				false,
				COL_GOLD_BRIGHT
			)
			age_btn.tooltip_text = "Переход в эпоху %s (%s)" % [AGE_META[next_age]["name"], AGE_META[next_age]["kanji"]]
			age_btn.pressed.connect(func() -> void:
				_cmd_age_up(bid)
				_play_click()
			)
			a_grid.add_child(age_btn)

		if is_market:
			for res_spec in [["wood", "Дерево"], ["food", "Рис"], ["stone", "Камень"]]:
				var rk: String = str(res_spec[0])
				var rl: String = str(res_spec[1])
				var buy_b := _make_cmd_tile("Купить %s" % rl, "+100 за золото", "icons/tech_market_koban.png", Vector2(174, 54), Color(0.09, 0.19, 0.13, 0.95))
				buy_b.pressed.connect(func() -> void:
					_cmd_trade(rk, true)
					_play_click()
				)
				a_grid.add_child(buy_b)

				var sell_b := _make_cmd_tile("Продать %s" % rl, "−100 за золото", "icons/tech_market_koban.png", Vector2(174, 54), Color(0.22, 0.15, 0.08, 0.95))
				sell_b.pressed.connect(func() -> void:
					_cmd_trade(rk, false)
					_play_click()
				)
				a_grid.add_child(sell_b)

		for raw_tk in tech_list:
			var tkey: String = str(raw_tk)
			var tmeta := _find_tech_meta_by_key(tkey)
			if tmeta.is_empty():
				continue
			var tname: String = str(tmeta.get("name", tkey))
			var age_req: int = int(tmeta.get("age_req", 1))
			var locked: bool = (not is_training) and (cur_age < age_req)
			var lock_txt: String = "Эпоха %s" % str(AGE_META[clampi(age_req, 1, 4)]["roman"]) if locked else ""
			var tbtn := _make_cmd_tile(tname, lock_txt, str(tmeta.get("icon_path", "")), Vector2(174, 56), Color(0.12, 0.10, 0.18, 0.94), locked, false, COL_MUTED, tmeta, false)
			tbtn.tooltip_text = "%s (Эпоха %d)\nСтоимость: %s\n%s" % [
				tname, age_req, _format_cost_tooltip(tmeta), str(tmeta.get("description", ""))
			]
			var cap_tk: String = tkey
			tbtn.pressed.connect(func() -> void:
				_cmd_research(bid, cap_tk)
				_play_click()
			)
			a_grid.add_child(tbtn)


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

	var karma_b := _make_portrait_action_card(
		"Свиток Кармы", "Кицунэ и Они", "icons/yokai_kitsune.png",
		Color(0.175, 0.135, 0.075, 0.96), COL_KITSUNE, "K", COL_KITSUNE
	)
	karma_b.tooltip_text = "Открыть Свиток Кармы [K]"
	karma_b.pressed.connect(func() -> void:
		toggle_karma_modal()
		_play_click()
	)
	grid.add_child(karma_b)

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
			world.sim_bridge.CmdMove(PackedInt32Array([uid]), pos.x, pos.z, false)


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
	var kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var hps: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	var orders: PackedInt32Array = snap.get("unit_orders", PackedInt32Array())
	var has_orders: bool = (orders.size() == ids.size())
	for i in range(ids.size()):
		if teams[i] != world.local_team or kinds[i] != 0 or hps[i] <= 0.0:
			continue
		if (flags[i] & 1) != 0: # Garrisoned
			continue
		if not has_orders or orders[i] == 0: # OrderKind.Idle == 0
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
		if k != 15 and k != 16 and k != 17 and k != 22:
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
			var hicon: String = str(meta.get("icon_path", "icons/hero_shiro.png"))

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
		_calligraphy_banner.show_callout(
			"狐",
			"БЛАГОДАТЬ КИЦУНЭ · %d" % (k_tier * 100),
			"Богиня Света одаряет ваш клан новой силой",
			COL_KITSUNE,
			1.9,
			false
		)
	_prev_kitsune_tier = k_tier

	if o_tier > _prev_oni_tier:
		_calligraphy_banner.show_callout(
			"鬼",
			"ПЕЧАТЬ ОНИ · %d" % (o_tier * 100),
			"Тёмная мощь демонов пробуждается на поле боя",
			COL_ONI,
			1.9,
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
		return "Нейтральный отряд" if team >= 5 else "Вражеский отряд"
	if kind == 0:
		return "Экономика · Строитель"
	if kind == 15:
		return "Герой Алтаря · Пламя"
	if kind == 16:
		return "Герой Алтаря · Солнце"
	if kind == 17:
		return "Герой Алтаря · Небо"
	if kind in [18, 19, 20, 21]:
		return "Демон Они · 鬼"
	if kind in [22, 23]:
		return "Призванный дух"
	var civ_only: String = str(meta.get("civ_only", ""))
	if not civ_only.is_empty():
		var cm := _find_civ_meta_by_key(civ_only)
		return "Элита · %s" % str(cm.get("name", "Клан"))
	var age_rom: String = str(AGE_META[clampi(int(meta.get("age_req", 1)), 1, 4)]["roman"])
	if kind == 8:
		return "Полководец · Эп. %s" % age_rom
	if kind == 9:
		return "Осада · Эп. %s" % age_rom
	if kind == 5:
		return "Разведка · Скрытность"
	if kind == 6:
		return "Монах · Исцеление"
	if kind in [3, 7]:
		return "Дальний бой · Эп. %s" % age_rom
	if kind == 4:
		return "Кавалерия · Эп. %s" % age_rom
	return "Пехота · Эп. %s" % age_rom


func _get_building_role_badge(bmeta: Dictionary, rec: Dictionary) -> String:
	if int(rec.get("team", -1)) != world.local_team:
		return "Чужая постройка"
	var constructed: bool = (int(rec.get("flags", 0)) & 1) != 0
	if not constructed:
		var pct: int = clampi(int(round(float(rec.get("progress", 0.0)) * 100.0)), 0, 99)
		return "Строительство · %d%%" % pct
	var b_age: int = clampi(int(bmeta.get("age_req", 1)), 1, 4)
	if float(bmeta.get("required_oni_karma", 0.0)) > 0.0:
		return "Храм Тьмы · Они"
	return "Постройка клана · Эпоха %s" % str(AGE_META[b_age]["roman"])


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
	if _btn_time != null:
		_btn_time.text = phase_name.split(" ")[0]


func _toggle_sim_pause() -> void:
	if _is_net_client():
		return
	_user_paused = not _user_paused
	if world != null and world.sim_bridge != null:
		world.sim_bridge.SetPaused(_user_paused)
	if _btn_pause != null:
		_btn_pause.text = "Пуск" if _user_paused else "Пауза"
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
	# Close [Enter] Chat, HUD sub-mode, or Karma scroll modal FIRST on [Esc] before Pause/Settings!
	if is_chat_focused():
		_close_chat_input()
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
	get_tree().reload_current_scene()


func _on_return_to_menu() -> void:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		nm.leave_room()
	if world != null and world.sim_bridge != null:
		world.sim_bridge.StopMatch()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _toggle_hud_visibility() -> void:
	_hud_visible = not _hud_visible
	_root.visible = _hud_visible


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
	if _is_net_client():
		if _btn_pause != null:
			_btn_pause.disabled = true
			_btn_pause.tooltip_text = "Паузой управляет Хост комнаты"
		if _btn_speed != null:
			_btn_speed.disabled = true
			_btn_speed.tooltip_text = "Скоростью управляет Хост комнаты"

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
	if is_host and rtt <= 0.1:
		_net_ping_lbl.text = "● %s · ХОСТ · Отлично" % net_label
	else:
		_net_ping_lbl.text = "● %s · %d ms · %s" % [net_label, int(round(rtt)), qual]
	_net_ping_lbl.add_theme_color_override("font_color", col)
	_net_ping_pill.tooltip_text = "Сетевой бой (%s)\nПинг: %.1f ms | Джиттер: %.1f ms\nRX: %.1f KB/s | TX: %.1f KB/s\n[Enter] — открыть чат" % [
		"Хост" if is_host else "Клиент", rtt, jitter, rx_k, tx_k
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
			world.sim_bridge.CmdMove(unit_ids, x, z, true)


func _cmd_set_rally_point(bid: int, x: float, z: float) -> void:
	if _is_net_client():
		_send_net_cmd("set_rally_point", [bid, x, z])
	elif world != null and world.sim_bridge != null and world.sim_bridge.has_method("CmdSetRallyPoint"):
		world.sim_bridge.CmdSetRallyPoint(bid, x, z)


func _cmd_train(bid: int, ukey: String) -> void:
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


func _cmd_cast_sunmo_gift() -> void:
	if _is_net_client():
		_send_net_cmd("cast_sunmo_gift", [])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdCastSunmoGift()


func _cmd_ungarrison(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("ungarrison", [bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdUngarrison(bid)


func _cmd_call_town_guards(bid: int) -> void:
	if _is_net_client():
		_send_net_cmd("call_town_guards", [bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdCallTownGuards(bid)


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
		_send_net_cmd("repair", [builders, bid])
	elif world != null and world.sim_bridge != null:
		world.sim_bridge.CmdRepair(builders, bid)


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
		_torii_lbl.text = "Тории %d/%d · %d:%02d" % [total, total, mm, ss]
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
		_torii_lbl.text = "Тории %d/%d" % [owned, total]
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
							push_toast("%s (%d/%d) — +1.5 Золота/с и +0.6 Духа/с · Удержите 3:00!" % [sname, owned, total], COL_GOLD_BRIGHT, 5.0)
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
					"%s · +1.5 Золота/с · +0.6 Духа/с · Удержите все %d для победы!" % [clean_name, total],
					COL_GOLD_BRIGHT,
					3.0,
					true
				)
			push_toast("%s (%d/%d) захвачены · +1.5 Золота/с и +0.6 Духа/с!" % [clean_name, owned, total], COL_GOLD_BRIGHT, 4.8)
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
					"Божественное Вознесение началось — удержите все 3 Тории 3:00!",
					Color(1.0, 0.78, 0.24, 1.0),
					2.6,
					true
				)
			push_toast("Все 3 Тории под контролем! +4.5 Золота/с · +1.8 Духа/с · Удержите 3:00!", COL_GOLD_BRIGHT, 5.2)
		else:
			if _calligraphy_banner != null:
				_calligraphy_banner.show_callout(
					"警鐘",
					"ВРАЖЕСКОЕ ВОЗНЕСЕНИЕ!",
					"Враг удерживает все 3 Тории — оспорьте святилище за 3:00!",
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
