extends Node
class_name SengokuNetworkManager

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Cloud WebSocket Multiplayer Engine (Render)
# Architecture:
#   - 100% Cloud Relay via WebSocketPeer (TLS) to Render.com (zero LAN/VPN/UPnP):
#       wss://okami-age-of-shoguns.onrender.com/ws
#   - Wire-compatible with live game/server/mp-server.mjs with zero server edits.
#   - Godot-prefixed room codes ("GD-...") isolate Godot 4K rooms in the browser.
#   - Host-Authoritative C# RtsSimulation on Team 0; Clients build deterministic
#     300x300m MapGenerator terrain locally (~55 ms) from start_match config.
#   - 15 Hz FastLZ + int16-centimeter Binary Delta Snapshots relayed over Render's
#     zero-parse handleRawStateSync fast path (keyframes, removals, events &
#     per-team RLE Fog-of-War flagged full=true/isDelta=false so never dropped).
#   - Authoritative Client -> Host commands (net_cmd) with Shift-queue parity,
#     per-team rate limiting, and host-side team ownership validation.
#   - 25-second mid-match auto-rejoin via reconnectToken + live cloud & E2E RTT.
# =============================================================================

const DEFAULT_CLOUD_WS_URL := "wss://okami-age-of-shoguns.onrender.com/ws"
const CLIENT_TYPE_TAG := "godot4k"
const MAX_SLOTS := 6
const SNAPSHOT_HZ := 15.0
const SNAPSHOT_INTERVAL := 1.0 / SNAPSHOT_HZ
const KEYFRAME_INTERVAL := 90 # Reliable TCP WebSocket: keyframe on tick 0, rejoin, request, & every ~6s
const PING_INTERVAL := 2.0
const RECONNECT_RETRY_INTERVAL := 1.5
const RECONNECT_MAX_ATTEMPTS := 15
const WS_BUFFER_BYTES := 4 * 1024 * 1024
const MAX_CMDS_PER_SEC := 45

const DEFAULT_CIVS := ["oda", "takeda", "tokugawa", "iga", "uesugi", "oda"]
const VALID_DIFFICULTIES := ["easy", "normal", "hard"]
const VALID_BRUSH_POWERS := ["bloom", "thunder", "gale", "sunrise"]
const CRITICAL_SYNC_EVENTS := [
	"brush_sunrise",
	"sacred_site_captured",
	"sacred_victory_started",
	"sacred_victory_broken",
	"demon_feast_kill",
	"sunmo_gift",
	"quest_accepted",
	"quest_completed",
	"quest_failed",
	"quest_samurai_depart",
	"diplomacy_proposal",
	"diplomacy_formed",
	"diplomacy_broken",
	"diplomacy_betrayal",
]
const SAMURAI_CODE_WORDS := [
	"ODA", "RYU", "KAZE", "SORA", "TORA", "KUMO",
	"MIZU", "KAGE", "SHIN", "RONIN", "KAMI", "TSUKI",
]

const UNIT_STRIDE := 44
const BLDG_STRIDE := 26 # +4B for finite farm food_remaining (u16) & max_food (u16)
const RES_STRIDE := 18
const ANIMAL_STRIDE := 18
const PROJ_STRIDE := 20

# Signals (Cloud Lobby Contract + In-Game WorldController / RtsHud Compatibility)
signal cloud_connection_changed(connected: bool, status_text: String)
signal rooms_list_updated(rooms: Array)
signal connection_state_changed(state: String, detail: String)
signal lobby_state_changed(lobby: Dictionary)
signal chat_message_received(sender_name: String, sender_team: int, text: String, timestamp: String)
signal match_launch_requested(init_dict: Dictionary)
signal remote_snapshot_received(snap: Dictionary)
signal remote_events_received(events: Array)
signal remote_fog_received(fog_version: int, fog_bytes: PackedByteArray)
signal telemetry_updated(stats: Dictionary)
signal command_routed(team: int, cmd_name: String)
signal returned_to_lobby(reason: String)
signal network_error(message: String)
signal room_closed(reason: String)
signal peer_reconnecting(team: int, player_name: String, grace_seconds: int)
signal peer_rejoined(team: int, player_name: String)

# Cloud WebSocket transport
var server_url: String = DEFAULT_CLOUD_WS_URL
var _ws: WebSocketPeer = null
var _ws_was_open: bool = false
var _connected_to_cloud: bool = false
var _cloud_status_text: String = "Не подключено к облаку"
var _pending_tx: Array[String] = []
var _intentional_close: bool = false
var _reconnect_after_close: bool = false

# Mid-match 25s auto-reconnect state
var _reconnect_token: String = ""
var _reconnecting_in_match: bool = false
var _reconnect_timer: float = 0.0
var _reconnect_attempts: int = 0

# Session role & room state
var _role: String = "none" # "none" | "host" | "client"
var _conn_state: String = "offline" # "offline" | "connecting" | "connected" | "in_room" | "in_game"
var room_code: String = ""
var local_player_name: String = "Сёгун"
var local_preferred_civ: String = "oda"
var _pending_join_civ: String = ""
var local_team: int = -1

# Lobby configuration (authoritative from server + Host match options)
var player_count: int = 2
var starting_age: int = 1
var difficulty_index: int = 1 # 0=easy, 1=normal, 2=hard
var difficulty: String = "normal"
var reveal_map: bool = false
var ai_bots_enabled: bool = true
var diplomacy_mode: bool = false
var team_alliances: PackedInt32Array = PackedInt32Array([0, 1, 2, 3, 4, 5])
var match_seed: int = 1337
var in_game: bool = false
var slots: Array = [] # Normalized Array of slot Dictionaries (0..player_count-1)
var open_rooms: Array = [] # Filtered Godot 4K open rooms from Render
var all_open_rooms: Array = [] # Full raw list from Render
var chat_history: Array = [] # Array of {sender, team, text, time}
var _pending_match_init: Dictionary = {}

# Host simulation binding & delta snapshot state
var _sim_bridge: Node = null
var _snap_accum: float = 0.0
var _snap_seq: int = 0
var _force_next_keyframe: bool = true
var _last_sent_fog_version: int = -1
var _last_sent_winner: int = -1
var _last_sent_sacred_victory_team: int = -1
var _last_sent_victory_reason: String = ""
var _last_sent_paused: bool = false
var _last_sent_game_speed: float = 1.0
var _prev_sacred_sig: String = ""
var _prev_solar_sig: String = ""
var _prev_team_dialogs_sig: String = ""
var _prev_enterprises_sig: String = ""
var _prev_quest_hints_sig: String = ""
var _prev_bldg_ent_sig: String = ""
var _prev_units: Dictionary = {}
var _prev_bldgs: Dictionary = {}
var _prev_res: Dictionary = {}
var _prev_animals: Dictionary = {}
var _cmd_rate_window_start: int = 0
var _cmd_rate_by_team: Dictionary = {}
var _cmd_seq: int = 0
var host_commands_received: int = 0
var snapshots_sent: int = 0

# Client snapshot reconstruction & buffers
var _client_has_keyframe: bool = false
var _client_last_seq: int = -1
var _client_units: Dictionary = {}
var _client_bldgs: Dictionary = {}
var _client_res: Dictionary = {}
var _client_animals: Dictionary = {}
var _client_sacred_sites: Array = []
var _client_solar_reveals: Array = []
var _client_team_dialogs: Dictionary = {}
var _client_enterprises: Array = []
var _client_quest_hints: Array = []
var _client_bldg_ent_map: Dictionary = {} # bldg_id (int) -> enterprise_id (int)
var _client_sunmo_caster_team: int = -1
var _client_samurai_quest_phase: int = 0
var _client_edoia_quest_phase: int = 0
var _client_sacred_victory_team: int = -1
var _client_sacred_victory_timer: float = 0.0
var _client_victory_reason: String = ""
var _client_keyframe_wait_sec: float = 0.0
var latest_remote_snapshot: Dictionary = {}
var latest_remote_fog: PackedByteArray = PackedByteArray()
var latest_remote_fog_version: int = -1
var _pending_remote_events: Array = []
var snapshots_received: int = 0
var keyframes_received: int = 0
var deltas_received: int = 0
var fog_updates_received: int = 0

# Live Cloud & E2E RTT Ping, Jitter & Bandwidth Telemetry
var _ping_accum: float = 0.0
var _bw_accum: float = 0.0
var _bytes_tx_window: int = 0
var _bytes_rx_window: int = 0
var total_bytes_tx: int = 0
var total_bytes_rx: int = 0
var total_snapshot_bytes_tx: int = 0
var total_snapshot_bytes_rx: int = 0
var _match_start_usec: int = 0
var tx_kbps: float = 0.0
var rx_kbps: float = 0.0
var cloud_ping_ms: int = 0
var e2e_ping_ms: int = 0
var local_ping_ms: int = 0
var rtt_ms: float = 0.0
var jitter_ms: float = 0.0
var _rtt_samples: Array[float] = []
var _prev_rtt_ms: float = -1.0
var peer_pings: Dictionary = {} # team -> int ms


func _ready() -> void:
	_parse_cmdline_server_override()
	_reset_slots()


func _exit_tree() -> void:
	disconnect_network()


func _parse_cmdline_server_override() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			var custom := arg.substr(9).strip_edges()
			if not custom.is_empty():
				server_url = custom


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)

	# Handle scheduled mid-match auto-reconnect to Render (25s grace window)
	if _reconnecting_in_match and _ws == null:
		_reconnect_timer -= dt
		if _reconnect_timer <= 0.0:
			_reconnect_attempts += 1
			if _reconnect_attempts > RECONNECT_MAX_ATTEMPTS:
				_reconnecting_in_match = false
				_emit_error("Не удалось переподключиться к облачной комнате (истекло 25 сек).")
				_reset_session_state(false)
			else:
				_reconnect_timer = RECONNECT_RETRY_INTERVAL
				_open_websocket(server_url)
		return

	if _ws == null:
		return

	_ws.poll()
	var state := _ws.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _ws_was_open:
			_ws_was_open = true
			_connected_to_cloud = true
			_cloud_status_text = "Подключено к Render Cloud"
			if _role == "none":
				_set_conn_state("connected", _cloud_status_text)
			cloud_connection_changed.emit(true, _cloud_status_text)

			if _reconnecting_in_match and not room_code.is_empty() and not _reconnect_token.is_empty():
				_send_json({
					"type": "rejoin",
					"roomCode": room_code,
					"reconnectToken": _reconnect_token,
					"name": local_player_name,
				})
			else:
				_flush_pending_tx()
				if _role == "none":
					request_rooms_list()
				_send_ping_probes()

		# Drain all incoming WebSocket JSON frames
		while _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _ws.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _ws.get_packet()
			if pkt.is_empty():
				continue
			_record_rx(pkt.size(), false)
			if _ws.was_string_packet():
				_handle_ws_text(pkt.get_string_from_utf8())

		# Periodic cloud + E2E RTT ping (every 2.0s)
		_ping_accum += dt
		if _ping_accum >= PING_INTERVAL:
			_ping_accum = 0.0
			_send_ping_probes()

		# Periodic bandwidth telemetry window (1.0s)
		_bw_accum += dt
		if _bw_accum >= 1.0:
			tx_kbps = (float(_bytes_tx_window) / 1024.0) / _bw_accum
			rx_kbps = (float(_bytes_rx_window) / 1024.0) / _bw_accum
			_bytes_tx_window = 0
			_bytes_rx_window = 0
			_bw_accum = 0.0
			telemetry_updated.emit(get_network_telemetry())

		# Client keyframe recovery safety check
		if _role == "client" and in_game and not _client_has_keyframe:
			_client_keyframe_wait_sec += dt
			if _client_keyframe_wait_sec >= 0.75:
				_client_keyframe_wait_sec = 0.0
				_send_json({"type": "request_keyframe"})

	elif state == WebSocketPeer.STATE_CLOSED:
		var close_code := _ws.get_close_code()
		var close_reason := _ws.get_close_reason()
		_ws = null
		_ws_was_open = false
		_connected_to_cloud = false

		if _intentional_close:
			_intentional_close = false
			var should_reopen := _reconnect_after_close
			_reconnect_after_close = false
			_cloud_status_text = "Отключено от облака"
			cloud_connection_changed.emit(false, _cloud_status_text)
			if should_reopen:
				connect_cloud(server_url)
			return

		# Unexpected disconnect: if mid-match with valid reconnect token, auto-rejoin within 25s grace!
		if in_game and _role != "none" and not room_code.is_empty() and not _reconnect_token.is_empty():
			_reconnecting_in_match = true
			_reconnect_attempts = 0
			_reconnect_timer = 0.8
			_cloud_status_text = "Переподключение к комнате %s..." % room_code
			cloud_connection_changed.emit(false, _cloud_status_text)
			_set_conn_state("connecting", _cloud_status_text)
			return

		var msg := "Потеряно соединение с сервером Render"
		if close_code > 0 and not close_reason.is_empty():
			msg = "%s (%d: %s)" % [msg, close_code, close_reason]
		_cloud_status_text = msg
		cloud_connection_changed.emit(false, _cloud_status_text)
		var was_in_room := _role != "none"
		_reset_session_state(false)
		if was_in_room:
			room_closed.emit(msg)
			returned_to_lobby.emit(msg)
		else:
			_emit_error(msg)


# =============================================================================
# 1. CLOUD WEBSOCKET CONNECTION & ROOM BROWSER
# =============================================================================

func connect_cloud(url: String = "") -> Error:
	var target := url.strip_edges()
	if not target.is_empty():
		server_url = target
	elif server_url.is_empty():
		server_url = DEFAULT_CLOUD_WS_URL

	if _ws != null:
		var st := _ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN or st == WebSocketPeer.STATE_CONNECTING:
			if st == WebSocketPeer.STATE_OPEN:
				cloud_connection_changed.emit(true, _cloud_status_text)
				if _role == "none":
					request_rooms_list()
			return OK

	_intentional_close = false
	_reconnect_after_close = false
	return _open_websocket(server_url)


func _open_websocket(url: String) -> Error:
	var ws := WebSocketPeer.new()
	ws.inbound_buffer_size = WS_BUFFER_BYTES
	ws.outbound_buffer_size = WS_BUFFER_BYTES

	var err: Error
	if url.begins_with("wss://"):
		err = ws.connect_to_url(url, TLSOptions.client())
	else:
		err = ws.connect_to_url(url)

	if err != OK:
		_ws = null
		_connected_to_cloud = false
		_cloud_status_text = "Ошибка подключения к облаку (код %d)" % err
		cloud_connection_changed.emit(false, _cloud_status_text)
		_set_conn_state("offline", _cloud_status_text)
		_emit_error(_cloud_status_text)
		return err

	_ws = ws
	_ws_was_open = false
	_cloud_status_text = "Подключение к Render Cloud..."
	if _role == "none":
		_set_conn_state("connecting", _cloud_status_text)
	cloud_connection_changed.emit(false, _cloud_status_text)
	return OK


func request_rooms_list() -> void:
	_send_or_queue({"type": "list_rooms"})


func get_open_rooms() -> Array:
	return open_rooms.duplicate(true)


func is_cloud_connected() -> bool:
	return _connected_to_cloud and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func get_server_url() -> String:
	return server_url


# =============================================================================
# 2. CLOUD ROOM CREATION, JOINING, LEAVING & LOBBY CONTROLS
# =============================================================================

func create_room(
	player_name: String = "Сёгун",
	civ: String = "oda",
	p_player_count: int = 2,
	p_starting_age: int = 1,
	custom_code: String = "",
	disabled_ai_teams: Array = [],
	p_diplomacy_mode: bool = false
) -> Error:
	local_player_name = _sanitize_name(player_name, "Сёгун")
	local_preferred_civ = _sanitize_civ(civ)
	player_count = clampi(p_player_count, 2, MAX_SLOTS)
	starting_age = clampi(p_starting_age, 1, 4)
	diplomacy_mode = p_diplomacy_mode
	if diplomacy_mode:
		team_alliances = PackedInt32Array([0, 1, 2, 3, 4, 5])
	_pending_join_civ = ""
	chat_history.clear()
	_reset_net_counters()
	in_game = false
	_reconnecting_in_match = false
	_reconnect_token = ""

	var code := _sanitize_room_code(custom_code)
	if code.is_empty():
		code = _generate_godot_room_code()

	var clean_disabled: Array = []
	for t in disabled_ai_teams:
		var ti := int(t)
		if ti >= 1 and ti < MAX_SLOTS and not clean_disabled.has(ti):
			clean_disabled.append(ti)

	var err := connect_cloud(server_url)
	if err != OK:
		return err

	_send_or_queue({
		"type": "host_open",
		"name": local_player_name,
		"civ": local_preferred_civ,
		"playerCount": player_count,
		"startingAge": starting_age,
		"roomCode": code,
		"disabledAiTeams": clean_disabled,
		"diplomacyMode": diplomacy_mode,
	})
	_set_conn_state("connecting", "Создание комнаты %s в облаке..." % code)
	return OK


func join_room(p_room_code: String, player_name: String = "Самурай", preferred_civ: String = "") -> Error:
	var code := _sanitize_room_code(p_room_code)
	if code.is_empty():
		_emit_error("Введите код комнаты (например, GD-ODA42).")
		return ERR_INVALID_PARAMETER

	local_player_name = _sanitize_name(player_name, "Самурай")
	_pending_join_civ = _sanitize_civ(preferred_civ) if not preferred_civ.strip_edges().is_empty() else ""
	if not _pending_join_civ.is_empty():
		local_preferred_civ = _pending_join_civ
	chat_history.clear()
	_reset_net_counters()
	in_game = false
	_reconnecting_in_match = false
	_reconnect_token = ""

	var err := connect_cloud(server_url)
	if err != OK:
		return err

	_send_or_queue({
		"type": "join",
		"roomCode": code,
		"name": local_player_name,
	})
	_set_conn_state("connecting", "Подключение к комнате %s..." % code)
	return OK


func leave_room(stay_connected: bool = true) -> void:
	var was_in_room := _role != "none" or not room_code.is_empty()
	_reconnecting_in_match = false
	_reconnect_token = ""
	_pending_tx.clear()
	_reset_session_state(false)

	if _ws != null:
		_intentional_close = true
		_reconnect_after_close = stay_connected
		_ws.close(1000, "leave_room")
		if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_ws = null
			_ws_was_open = false
			_connected_to_cloud = false
			_intentional_close = false
			if stay_connected:
				connect_cloud(server_url)
	elif stay_connected:
		connect_cloud(server_url)

	if was_in_room:
		_emit_lobby_state()


func disconnect_network() -> void:
	var was_active := _ws != null or _connected_to_cloud or _role != "none" or not room_code.is_empty()
	_reconnecting_in_match = false
	_reconnect_token = ""
	_pending_tx.clear()
	_intentional_close = true
	_reconnect_after_close = false
	if _ws != null:
		_ws.close(1000, "disconnect")
		_ws = null
	_ws_was_open = false
	_connected_to_cloud = false
	_cloud_status_text = "Отключено от облака"
	_reset_session_state(false)
	if was_active:
		cloud_connection_changed.emit(false, _cloud_status_text)
		_emit_lobby_state()


func set_local_civ(civ: String) -> void:
	var clean := _sanitize_civ(civ)
	local_preferred_civ = clean
	if _role == "none" or local_team < 0:
		return
	_send_or_queue({
		"type": "set_civ",
		"team": local_team,
		"civ": clean,
	})


func set_local_clan(clan_id: String) -> void:
	set_local_civ(clan_id)


func set_slot_civ(slot_idx: int, civ: String) -> void:
	if _role != "host" or slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	var clean := _sanitize_civ(civ)
	if slot_idx == local_team:
		local_preferred_civ = clean
	_send_or_queue({
		"type": "set_civ",
		"team": slot_idx,
		"civ": clean,
	})


func set_slot_clan(slot_idx: int, clan_id: String) -> void:
	set_slot_civ(slot_idx, clan_id)


func get_local_civ() -> String:
	if local_team >= 0 and local_team < slots.size() and is_multiplayer_active():
		return _sanitize_civ(str(slots[local_team].get("civ", local_preferred_civ)))
	return _sanitize_civ(local_preferred_civ)


func get_local_clan() -> String:
	return get_local_civ()


func set_room_config(p_player_count: int, p_starting_age: int) -> void:
	if _role != "host" or in_game:
		return
	player_count = clampi(p_player_count, 2, MAX_SLOTS)
	starting_age = clampi(p_starting_age, 1, 4)
	_send_or_queue({
		"type": "set_config",
		"playerCount": player_count,
		"startingAge": starting_age,
	})


func set_map_player_count(count: int) -> void:
	set_room_config(count, starting_age)


func set_starting_age(age: int) -> void:
	set_room_config(player_count, age)


func set_slot_ai(slot_idx: int, enabled: bool) -> void:
	if _role != "host" or in_game or slot_idx < 1 or slot_idx >= MAX_SLOTS:
		return
	_send_or_queue({
		"type": "set_slot_ai",
		"team": slot_idx,
		"enabled": enabled,
	})


func set_all_ai_enabled(enabled: bool) -> void:
	if _role != "host" or in_game:
		return
	ai_bots_enabled = enabled
	_send_or_queue({
		"type": "remove_all_ai",
		"enabled": enabled,
	})


func set_ai_bots_enabled(enabled: bool) -> void:
	set_all_ai_enabled(enabled)


func set_difficulty(diff: Variant) -> void:
	if _role != "host":
		return
	if diff is int:
		difficulty_index = clampi(int(diff), 0, 2)
		difficulty = VALID_DIFFICULTIES[difficulty_index]
	else:
		var key := str(diff).strip_edges().to_lower()
		if key == "easy":
			difficulty_index = 0
			difficulty = "easy"
		elif key == "hard":
			difficulty_index = 2
			difficulty = "hard"
		else:
			difficulty_index = 1
			difficulty = "normal"
	_emit_lobby_state()


func set_reveal_map(reveal: bool) -> void:
	if _role != "host":
		return
	reveal_map = reveal
	_emit_lobby_state()


func set_diplomacy_mode(enabled: bool) -> void:
	if _role != "host" or in_game:
		return
	diplomacy_mode = enabled
	if diplomacy_mode:
		for i in range(MAX_SLOTS):
			team_alliances[i] = i
	_emit_lobby_state()


func set_slot_alliance(slot_idx: int, alliance_id: int) -> void:
	if _role != "host" or in_game or slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	while team_alliances.size() < MAX_SLOTS:
		team_alliances.append(team_alliances.size())
	team_alliances[slot_idx] = clampi(alliance_id, 0, MAX_SLOTS - 1)
	_emit_lobby_state()


func set_team_alliances(arr: PackedInt32Array) -> void:
	if _role != "host" or in_game:
		return
	while team_alliances.size() < MAX_SLOTS:
		team_alliances.append(team_alliances.size())
	for i in range(MAX_SLOTS):
		team_alliances[i] = clampi(arr[i], 0, MAX_SLOTS - 1) if i < arr.size() else i
	_emit_lobby_state()


func set_match_seed(seed_val: int) -> void:
	if _role != "host":
		return
	match_seed = seed_val
	_emit_lobby_state()


func send_chat(text: String) -> void:
	var msg := text.strip_edges()
	if msg.is_empty() or _role == "none":
		return
	if msg.length() > 140:
		msg = msg.substr(0, 140)
	_send_or_queue({
		"type": "chat",
		"text": msg,
	})


func can_launch_match() -> bool:
	if _role != "host" or in_game or not is_cloud_connected():
		return false
	var active_count := 0
	for s in slots:
		if bool(s.get("enabled", false)) or bool(s.get("is_human", false)):
			active_count += 1
	return active_count >= 1


func launch_match() -> bool:
	if _role != "host" or in_game or not is_cloud_connected():
		return false

	if match_seed <= 0 or match_seed == 1337:
		match_seed = int(Time.get_unix_time_from_system()) % 899999 + 100000

	var slot_civs: Array = []
	var player_names: Array = []
	var human_teams: Array = []
	var active_teams: Array = []
	var max_active := 1

	for i in range(MAX_SLOTS):
		if i < slots.size():
			var s: Dictionary = slots[i]
			slot_civs.append(_sanitize_civ(str(s.get("civ", DEFAULT_CIVS[i]))))
			player_names.append(str(s.get("name", "")))
			var is_hum := bool(s.get("is_human", false))
			var is_en := bool(s.get("enabled", false)) or is_hum
			if is_hum:
				human_teams.append(i)
			if is_en:
				active_teams.append(i)
				if i > max_active:
					max_active = i
		else:
			slot_civs.append(DEFAULT_CIVS[i])
			player_names.append("")

	if active_teams.is_empty():
		active_teams.append(0)
	if human_teams.is_empty():
		human_teams.append(0)

	var effective_map_players := clampi(maxi(active_teams.size(), max_active + 1), 2, MAX_SLOTS)
	var out_alliances: Array = []
	for i in range(MAX_SLOTS):
		if diplomacy_mode:
			out_alliances.append(i)
		elif i < team_alliances.size():
			out_alliances.append(clampi(team_alliances[i], 0, MAX_SLOTS - 1))
		else:
			out_alliances.append(i)

	var config := {
		"client_type": CLIENT_TYPE_TAG,
		"engine": "godot",
		"seed": match_seed,
		"match_seed": match_seed,
		"slot_civs": slot_civs,
		"human_teams": human_teams,
		"active_teams": active_teams,
		"player_names": player_names,
		"team_alliances": out_alliances,
		"diplomacy_mode": diplomacy_mode,
		"difficulty": difficulty,
		"difficulty_index": difficulty_index,
		"reveal_map": reveal_map,
		"starting_age": starting_age,
		"map_player_count": effective_map_players,
		"ai_bots_enabled": ai_bots_enabled,
		"room_code": room_code,
	}

	_send_json({
		"type": "start_match",
		"config": config,
	})
	return true


func get_lobby_state() -> Dictionary:
	return {
		"role": _role,
		"conn_state": _conn_state,
		"connected_to_cloud": _connected_to_cloud,
		"server_url": server_url,
		"room_code": room_code,
		"local_team": local_team,
		"is_host": _role == "host",
		"player_count": player_count,
		"starting_age": starting_age,
		"difficulty": difficulty_index,
		"difficulty_key": difficulty,
		"reveal_map": reveal_map,
		"ai_bots_enabled": ai_bots_enabled,
		"diplomacy_mode": diplomacy_mode,
		"team_alliances": team_alliances.duplicate(),
		"match_seed": match_seed,
		"in_game": in_game,
		"cloud_ping_ms": cloud_ping_ms,
		"e2e_ping_ms": e2e_ping_ms,
		"slots": slots.duplicate(true),
	}


# =============================================================================
# 3. INCOMING WEBSOCKET MESSAGE DISPATCH (LIVE mp-server.mjs PROTOCOL)
# =============================================================================

func _handle_ws_text(raw_text: String) -> void:
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed
	var mtype := str(msg.get("type", ""))

	match mtype:
		"welcome":
			_handle_welcome(msg)
		"lobby_state":
			var lob: Variant = msg.get("lobby", {})
			if lob is Dictionary:
				_apply_server_lobby(lob)
		"rooms_list":
			_handle_rooms_list(msg)
		"chat":
			_handle_incoming_chat(msg)
		"start_match":
			_handle_start_match(msg)
		"state_sync":
			_handle_incoming_state_sync(msg)
		"net_cmd":
			_handle_incoming_net_cmd(msg)
		"request_keyframe":
			if _role == "host":
				_force_next_keyframe = true
		"net_pong":
			var sent_t := int(msg.get("t", 0))
			if sent_t > 0:
				var sample := maxf(1.0, float(Time.get_ticks_msec() - sent_t))
				if sample < 1200.0:
					cloud_ping_ms = int(round(sample))
					if _role != "client":
						_record_rtt_sample(sample)
					telemetry_updated.emit(get_network_telemetry())
		"e2e_ping":
			if _role == "host":
				var from_team := int(msg.get("fromTeam", -1))
				if from_team >= 0:
					_send_json({
						"type": "e2e_pong",
						"toTeam": from_team,
						"t": int(msg.get("t", 0)),
					})
		"e2e_pong":
			if _role == "client":
				var sent_t := int(msg.get("t", 0))
				if sent_t > 0:
					var sample := maxf(1.0, float(Time.get_ticks_msec() - sent_t))
					if sample < 1200.0:
						e2e_ping_ms = int(round(sample))
						local_ping_ms = e2e_ping_ms
						_record_rtt_sample(sample)
						peer_pings[local_team] = e2e_ping_ms
						_sync_slot_pings_from_table()
						_send_json({
							"type": "client_rtt",
							"rtt": e2e_ping_ms,
						})
						telemetry_updated.emit(get_network_telemetry())
		"client_rtt":
			if _role == "host":
				var pteam := int(msg.get("team", -1))
				var prtt := clampi(int(round(float(msg.get("rtt", 0)))), 0, 2000)
				if pteam >= 0:
					peer_pings[pteam] = prtt
					e2e_ping_ms = prtt
					_sync_slot_pings_from_table()
					if not in_game:
						_emit_lobby_state()
					telemetry_updated.emit(get_network_telemetry())
		"peer_reconnecting":
			var rteam := int(msg.get("team", -1))
			var rname := str(msg.get("name", "Игрок"))
			var gsec := int(msg.get("graceSeconds", 25))
			peer_reconnecting.emit(rteam, rname, gsec)
			_append_and_emit_chat("Система", -1, "%s потерял связь (ожидание %d сек)..." % [rname, gsec], _format_clock())
		"peer_rejoined":
			var rteam := int(msg.get("team", -1))
			var rname := str(msg.get("name", "Игрок"))
			if _role == "host":
				_force_next_keyframe = true
			peer_rejoined.emit(rteam, rname)
			_append_and_emit_chat("Система", -1, "%s переподключился к бою!" % rname, _format_clock())
		"host_closed":
			var reason := str(msg.get("reason", msg.get("message", "Хост закрыл комнату.")))
			_reconnecting_in_match = false
			_reconnect_token = ""
			_reset_session_state(true)
			_set_conn_state("connected", reason)
			room_closed.emit(reason)
			returned_to_lobby.emit(reason)
			_emit_lobby_state()
		"error":
			var err_msg := str(msg.get("message", "Ошибка облачного сервера"))
			if _reconnecting_in_match:
				_reconnecting_in_match = false
				_reconnect_token = ""
				_reset_session_state(true)
				room_closed.emit(err_msg)
				returned_to_lobby.emit(err_msg)
			elif _role == "none":
				_set_conn_state("connected" if _connected_to_cloud else "offline", err_msg)
			_emit_error(err_msg)
		"cmd_feedback":
			var ok := bool(msg.get("ok", true))
			var reason := str(msg.get("reason", ""))
			if not ok and not reason.is_empty():
				_emit_error(reason)


func _handle_welcome(msg: Dictionary) -> void:
	var was_rejoin := bool(msg.get("rejoined", false))
	local_team = int(msg.get("team", 0))
	var is_h := bool(msg.get("isHost", false))
	_role = "host" if is_h else "client"
	room_code = str(msg.get("roomCode", room_code)).strip_edges().to_upper()
	_reconnect_token = str(msg.get("reconnectToken", _reconnect_token))
	_reconnecting_in_match = false
	_reconnect_attempts = 0

	var lob: Variant = msg.get("lobby", {})
	if lob is Dictionary:
		_apply_server_lobby(lob)
	if is_h and diplomacy_mode:
		_emit_lobby_state()

	if was_rejoin:
		if _role == "host":
			_force_next_keyframe = true
		else:
			_send_json({"type": "request_keyframe"})
		_set_conn_state("in_game" if in_game else "in_room", "Переподключено к комнате %s" % room_code)
	else:
		_set_conn_state("in_room", "Комната %s (%s)" % [room_code, "Хост" if is_h else "Клан %d" % (local_team + 1)])
		# If client chose a preferred clan before joining, sync it cleanly right after welcome
		if not is_h and not _pending_join_civ.is_empty():
			var want_civ := _pending_join_civ
			_pending_join_civ = ""
			if local_team >= 0 and local_team < slots.size() and str(slots[local_team].get("civ", "")) != want_civ:
				set_local_civ(want_civ)

	_send_ping_probes()


func _apply_server_lobby(lob: Dictionary) -> void:
	if lob.has("roomCode"):
		room_code = str(lob.get("roomCode", room_code)).strip_edges().to_upper()
	player_count = clampi(int(lob.get("playerCount", player_count)), 2, MAX_SLOTS)
	starting_age = clampi(int(lob.get("startingAge", starting_age)), 1, 4)
	if not in_game:
		in_game = bool(lob.get("started", false))

	var raw_slots: Variant = lob.get("slots", [])
	var normalized: Array = []
	var any_ai_on := false

	if raw_slots is Array:
		for i in range(raw_slots.size()):
			var raw: Dictionary = raw_slots[i] if raw_slots[i] is Dictionary else {}
			var team_i := int(raw.get("team", i))
			var is_hum := bool(raw.get("isHuman", false))
			var is_h := bool(raw.get("isHost", team_i == 0 and is_hum))
			var conn := bool(raw.get("connected", false))
			var ai_en := bool(raw.get("aiEnabled", true))
			var is_ai := (not is_hum) and ai_en
			var enabled := is_hum or ai_en
			if is_ai:
				any_ai_on = true
			var civ_k := _sanitize_civ(str(raw.get("civ", DEFAULT_CIVS[team_i % DEFAULT_CIVS.size()])))
			var pms := 0 if is_h else int(peer_pings.get(team_i, 0))
			normalized.append({
				"team": team_i,
				"name": str(raw.get("name", "")),
				"civ": civ_k,
				"is_human": is_hum,
				"is_host": is_h,
				"connected": conn,
				"is_ai": is_ai,
				"ai_enabled": ai_en,
				"enabled": enabled,
				"ready": true if (is_h or is_ai or conn) else false,
				"ping_ms": pms,
			})

	if not normalized.is_empty():
		slots = normalized
		ai_bots_enabled = any_ai_on
		if local_team >= 0 and local_team < slots.size():
			local_preferred_civ = _sanitize_civ(str(slots[local_team].get("civ", local_preferred_civ)))

	_emit_lobby_state()


func _handle_rooms_list(msg: Dictionary) -> void:
	var raw_rooms: Variant = msg.get("rooms", [])
	all_open_rooms.clear()
	open_rooms.clear()

	if raw_rooms is Array:
		for item in raw_rooms:
			if not (item is Dictionary):
				continue
			var r: Dictionary = item
			var code := str(r.get("roomCode", "")).strip_edges().to_upper()
			var is_gd := code.begins_with("GD") or code.begins_with("GODOT")
			var entry := {
				"roomCode": code,
				"room_code": code,
				"hostName": str(r.get("hostName", "Сёгун-Хост")),
				"host_name": str(r.get("hostName", "Сёгун-Хост")),
				"humanCount": int(r.get("humanCount", 1)),
				"human_count": int(r.get("humanCount", 1)),
				"playerCount": int(r.get("playerCount", 2)),
				"player_count": int(r.get("playerCount", 2)),
				"startingAge": int(r.get("startingAge", 1)),
				"starting_age": int(r.get("startingAge", 1)),
				"started": bool(r.get("started", false)),
				"is_godot_room": is_gd,
			}
			all_open_rooms.append(entry)
			if is_gd:
				open_rooms.append(entry)

	rooms_list_updated.emit(open_rooms.duplicate(true))


func _handle_incoming_chat(msg: Dictionary) -> void:
	var sender := str(msg.get("sender", "Система"))
	var text := str(msg.get("text", "")).strip_edges()
	if text.is_empty():
		return
	var sender_team := -1
	if sender != "Система":
		for s in slots:
			if str(s.get("name", "")) == sender and bool(s.get("is_human", false)):
				sender_team = int(s.get("team", -1))
				break
	_append_and_emit_chat(sender, sender_team, text, _format_clock())


func _handle_start_match(msg: Dictionary) -> void:
	var lob: Variant = msg.get("lobby", {})
	if lob is Dictionary:
		_apply_server_lobby(lob)

	var cfg: Dictionary = msg.get("config", {}) if msg.get("config") is Dictionary else {}
	var ctype := str(cfg.get("client_type", ""))
	if not ctype.is_empty() and ctype != CLIENT_TYPE_TAG:
		_emit_error("Комната запущена на несовместимом движке (%s). Требуется Godot 4K." % ctype)
		return

	var slot_civs := _to_string_arr(cfg.get("slot_civs", []))
	while slot_civs.size() < MAX_SLOTS:
		var idx := slot_civs.size()
		var fallback: String = str(slots[idx].get("civ", DEFAULT_CIVS[idx])) if idx < slots.size() else str(DEFAULT_CIVS[idx])
		slot_civs.append(_sanitize_civ(fallback))

	var player_names := _to_string_arr(cfg.get("player_names", []))
	while player_names.size() < MAX_SLOTS:
		var idx := player_names.size()
		player_names.append(str(slots[idx].get("name", "")) if idx < slots.size() else "")

	var human_teams := _to_int32_arr(cfg.get("human_teams", []))
	if human_teams.is_empty():
		for s in slots:
			if bool(s.get("is_human", false)):
				human_teams.append(int(s.get("team", 0)))
		if human_teams.is_empty():
			human_teams.append(0)

	var active_teams := _to_int32_arr(cfg.get("active_teams", []))
	if active_teams.is_empty():
		for s in slots:
			if bool(s.get("enabled", false)) or bool(s.get("is_human", false)):
				active_teams.append(int(s.get("team", 0)))
		if active_teams.is_empty():
			active_teams = PackedInt32Array([0, 1])

	var mp_seed := int(cfg.get("seed", cfg.get("match_seed", match_seed)))
	var mp_diff_key := _normalize_difficulty_key(cfg.get("difficulty", difficulty))
	var mp_diff_idx := VALID_DIFFICULTIES.find(mp_diff_key)
	if mp_diff_idx < 0:
		mp_diff_idx = 1
	var mp_rev := bool(cfg.get("reveal_map", reveal_map))
	var mp_age := clampi(int(cfg.get("starting_age", starting_age)), 1, 4)
	var mp_pcount := clampi(int(cfg.get("map_player_count", maxi(2, active_teams.size()))), 2, MAX_SLOTS)
	var mp_dip := bool(cfg.get("diplomacy_mode", diplomacy_mode))
	var mp_alliances := _to_int32_arr(cfg.get("team_alliances", []))
	while mp_alliances.size() < MAX_SLOTS:
		var idx := mp_alliances.size()
		mp_alliances.append(idx)

	match_seed = mp_seed
	difficulty = mp_diff_key
	difficulty_index = mp_diff_idx
	reveal_map = mp_rev
	starting_age = mp_age
	diplomacy_mode = mp_dip
	team_alliances = mp_alliances
	in_game = true

	_reset_match_replication_state()

	_pending_match_init = {
		"client_type": CLIENT_TYPE_TAG,
		"slot_civs": slot_civs,
		"human_teams": human_teams,
		"active_teams": active_teams,
		"player_names": player_names,
		"team_alliances": mp_alliances,
		"diplomacy_mode": mp_dip,
		"map_player_count": mp_pcount,
		"starting_age": mp_age,
		"difficulty": mp_diff_key,
		"difficulty_index": mp_diff_idx,
		"seed": mp_seed,
		"match_seed": mp_seed,
		"reveal_map": mp_rev,
		"ai_bots_enabled": bool(cfg.get("ai_bots_enabled", ai_bots_enabled)),
		"room_code": room_code,
		"your_team": maxi(0, local_team),
		"is_host": _role == "host",
	}

	_set_conn_state("in_game", "Облачный бой %s запущен (Клан %d)" % [room_code, maxi(0, local_team) + 1])
	_emit_lobby_state()
	match_launch_requested.emit(_pending_match_init.duplicate(true))


# =============================================================================
# 4. HOST -> CLIENT FAST-PATH BINARY DELTA SNAPSHOTS OVER RENDER WEBSOCKET
# =============================================================================

func bind_sim_bridge(bridge: Node) -> void:
	_sim_bridge = bridge


func unbind_sim_bridge() -> void:
	_sim_bridge = null


func _has_connected_remote_clients() -> bool:
	for s in slots:
		if int(s.get("team", 0)) > 0 and bool(s.get("is_human", false)) and bool(s.get("connected", false)):
			return true
	return false


func host_broadcast_snapshot(
	snap: Dictionary,
	events: Array = [],
	sim_bridge: Node = null,
	force_send: bool = false
) -> void:
	if _role != "host" or not in_game or snap.is_empty() or not is_cloud_connected():
		return
	if sim_bridge != null:
		_sim_bridge = sim_bridge
	if not _has_connected_remote_clients():
		return

	# Collect per-client RLE Fog-of-War ONLY when fog_version changed
	var fog_ver := int(snap.get("fog_version", -1))
	var fog_payload: Dictionary = {}
	if _sim_bridge != null and fog_ver != _last_sent_fog_version and _sim_bridge.has_method("GetTeamFogRle"):
		_last_sent_fog_version = fog_ver
		for s in slots:
			var t := int(s.get("team", 0))
			if t > 0 and bool(s.get("is_human", false)) and bool(s.get("connected", false)):
				var rle: PackedByteArray = _sim_bridge.GetTeamFogRle(t)
				if not rle.is_empty():
					fog_payload[t] = rle

	var now_sec := Time.get_ticks_usec() * 0.000001
	var winner := int(snap.get("winner", -1))
	var winner_changed := winner != _last_sent_winner and winner >= 0
	var sv_team := int(snap.get("sacred_victory_team", -1))
	var v_reason := str(snap.get("victory_reason", ""))
	var sacred_changed := (sv_team != _last_sent_sacred_victory_team) or (v_reason != _last_sent_victory_reason)
	var td_raw_chk: Variant = snap.get("team_dialogs", {})
	var td_sig_chk := _build_team_dialogs_sig(td_raw_chk if td_raw_chk is Dictionary else {})
	var dialogs_changed := td_sig_chk != _prev_team_dialogs_sig
	var paused_now := bool(snap.get("paused", false))
	var gspeed_now := float(snap.get("game_speed", 1.0))
	var pause_or_speed_changed := (paused_now != _last_sent_paused) or (absf(gspeed_now - _last_sent_game_speed) > 0.01)
	var has_critical_ev := _has_critical_event(events)
	var has_urgent := (not events.is_empty()) or (not fog_payload.is_empty()) or winner_changed or sacred_changed or dialogs_changed or pause_or_speed_changed

	if not force_send and not _force_next_keyframe and not has_urgent:
		if (now_sec - _snap_accum) < SNAPSHOT_INTERVAL:
			return
	_snap_accum = now_sec

	var is_keyframe := _force_next_keyframe or (_snap_seq == 0) or ((_snap_seq % KEYFRAME_INTERVAL) == 0) or winner_changed
	_force_next_keyframe = false
	if winner_changed:
		_last_sent_winner = winner
	if sacred_changed:
		_last_sent_sacred_victory_team = sv_team
		_last_sent_victory_reason = v_reason
	_last_sent_paused = paused_now
	_last_sent_game_speed = gspeed_now
	_snap_seq += 1

	var enc: Dictionary = _encode_delta_snapshot(snap, is_keyframe, events, fog_payload, fog_ver, pause_or_speed_changed)
	var raw: PackedByteArray = var_to_bytes(enc["pkt"])
	var comp: PackedByteArray = raw.compress(FileAccess.COMPRESSION_FASTLZ)
	var b64: String = Marshalls.raw_to_base64(comp)

	# Keyframes, removals, critical/reliable events (brush_sunrise, sacred_site_captured,
	# sacred_victory_started/broken, demon_feast_kill), fog updates, sacred/solar state
	# transitions, and victory frames are marked full=true/isDelta=false within the first
	# 160 bytes so mp-server.mjs zero-parse fast path NEVER drops/coalesces them!
	var is_critical: bool = (
		is_keyframe
		or bool(enc["has_removals"])
		or bool(enc.get("has_state_critical", false))
		or has_urgent
		or has_critical_ev
	)
	var cur_tick := int(snap.get("tick", 0))
	var json_str := '{"type":"state_sync","isDelta":%s,"full":%s,"seq":%d,"tick":%d,"raw_len":%d,"b64":"%s"}' % [
		"false" if is_critical else "true",
		"true" if is_critical else "false",
		_snap_seq,
		cur_tick,
		raw.size(),
		b64,
	]

	var sent_bytes := json_str.length()
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(json_str)
		snapshots_sent += 1
		_record_tx(sent_bytes, true)


func _encode_delta_snapshot(
	snap: Dictionary,
	is_keyframe: bool,
	events: Array,
	fog_payload: Dictionary,
	fog_ver: int,
	pause_or_speed_changed: bool = false
) -> Dictionary:
	# --- UNITS DELTA ---
	var u_ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var u_kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var u_teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var u_pos: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var u_rot: PackedFloat32Array = snap.get("unit_rotations", PackedFloat32Array())
	var u_hp: PackedFloat32Array = snap.get("unit_hp", PackedFloat32Array())
	var u_mhp: PackedFloat32Array = snap.get("unit_max_hp", PackedFloat32Array())
	var u_anims: PackedInt32Array = snap.get("unit_anims", PackedInt32Array())
	var u_anim_t: PackedFloat32Array = snap.get("unit_anim_times", PackedFloat32Array())
	var u_flags: PackedInt32Array = snap.get("unit_flags", PackedInt32Array())
	var u_hlvl: PackedInt32Array = snap.get("unit_hero_levels", PackedInt32Array())
	var u_mana: PackedFloat32Array = snap.get("unit_hero_mana", PackedFloat32Array())
	var u_mmana: PackedFloat32Array = snap.get("unit_hero_max_mana", PackedFloat32Array())
	var u_pid: PackedInt32Array = snap.get("unit_possessing_ids", PackedInt32Array())
	var u_pprog: PackedFloat32Array = snap.get("unit_possess_progress", PackedFloat32Array())
	var u_pby: PackedInt32Array = snap.get("unit_being_possessed_by", PackedInt32Array())
	var u_stance: PackedInt32Array = snap.get("unit_stances", PackedInt32Array())
	var u_form: PackedInt32Array = snap.get("unit_formations", PackedInt32Array())
	var u_ord: PackedInt32Array = snap.get("unit_orders", PackedInt32Array())

	var u_seen: Dictionary = {}
	var u_changed := PackedInt32Array()
	for i in range(u_ids.size()):
		var id := u_ids[i]
		var p := u_pos[i]
		var x_cm := clampi(int(round(p.x * 100.0)), -32767, 32767)
		var y_cm := clampi(int(round(p.y * 100.0)), -32767, 32767)
		var z_cm := clampi(int(round(p.z * 100.0)), -32767, 32767)
		var rot_i := clampi(int(round(wrapf(u_rot[i], -PI, PI) * 10000.0)), -32767, 32767)
		var hp_i := clampi(int(round(u_hp[i] * 2.0)), 0, 65535)
		var mhp_i := clampi(int(round(u_mhp[i] * 2.0)), 0, 65535)
		var mana_i := clampi(int(round(u_mana[i] * 4.0)), 0, 65535)
		var sig: Array = [x_cm, y_cm, z_cm, rot_i, hp_i, mhp_i, u_anims[i], u_flags[i], u_ord[i], u_stance[i], u_form[i], u_hlvl[i], mana_i, u_pid[i], u_pby[i], u_teams[i]]
		u_seen[id] = sig
		if is_keyframe or not _prev_units.has(id) or _prev_units[id] != sig:
			u_changed.append(i)

	var u_rm := PackedInt32Array()
	if not is_keyframe:
		for old_id in _prev_units.keys():
			if not u_seen.has(old_id):
				u_rm.append(int(old_id))
	_prev_units = u_seen

	var u_bin := PackedByteArray()
	u_bin.resize(u_changed.size() * UNIT_STRIDE)
	for out_i in range(u_changed.size()):
		var i := u_changed[out_i]
		var o := out_i * UNIT_STRIDE
		var p := u_pos[i]
		u_bin.encode_s32(o + 0, u_ids[i])
		u_bin[o + 4] = u_kinds[i] & 0xFF
		u_bin[o + 5] = u_teams[i] & 0xFF
		u_bin[o + 6] = u_anims[i] & 0xFF
		u_bin[o + 7] = u_hlvl[i] & 0xFF
		u_bin[o + 8] = u_stance[i] & 0xFF
		u_bin[o + 9] = u_form[i] & 0xFF
		u_bin[o + 10] = u_ord[i] & 0xFF
		u_bin[o + 11] = 0
		u_bin.encode_s16(o + 12, clampi(int(round(p.x * 100.0)), -32767, 32767))
		u_bin.encode_s16(o + 14, clampi(int(round(p.y * 100.0)), -32767, 32767))
		u_bin.encode_s16(o + 16, clampi(int(round(p.z * 100.0)), -32767, 32767))
		u_bin.encode_s16(o + 18, clampi(int(round(wrapf(u_rot[i], -PI, PI) * 10000.0)), -32767, 32767))
		u_bin.encode_u16(o + 20, clampi(int(round(u_hp[i] * 2.0)), 0, 65535))
		u_bin.encode_u16(o + 22, clampi(int(round(u_mhp[i] * 2.0)), 0, 65535))
		u_bin.encode_u16(o + 24, clampi(int(round(fmod(maxf(0.0, u_anim_t[i]), 60.0) * 100.0)), 0, 65535))
		u_bin.encode_s32(o + 26, u_flags[i])
		u_bin.encode_u16(o + 30, clampi(int(round(u_mana[i] * 4.0)), 0, 65535))
		u_bin.encode_u16(o + 32, clampi(int(round(u_mmana[i] * 4.0)), 0, 65535))
		u_bin.encode_s32(o + 34, u_pid[i])
		u_bin.encode_u16(o + 38, clampi(int(round(clampf(u_pprog[i], 0.0, 1.0) * 10000.0)), 0, 65535))
		u_bin.encode_s32(o + 40, u_pby[i])

	# --- BUILDINGS DELTA (with finite rice-farm food_remaining & max_food) ---
	var b_ids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
	var b_kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var b_pos: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var b_rot: PackedFloat32Array = snap.get("bldg_rotations", PackedFloat32Array())
	var b_hp: PackedFloat32Array = snap.get("bldg_hp", PackedFloat32Array())
	var b_mhp: PackedFloat32Array = snap.get("bldg_max_hp", PackedFloat32Array())
	var b_prog: PackedFloat32Array = snap.get("bldg_progress", PackedFloat32Array())
	var b_flags: PackedInt32Array = snap.get("bldg_flags", PackedInt32Array())
	var b_food: PackedFloat32Array = snap.get("bldg_food_remaining", PackedFloat32Array())
	var b_mfood: PackedFloat32Array = snap.get("bldg_max_food", PackedFloat32Array())

	var b_seen: Dictionary = {}
	var b_changed := PackedInt32Array()
	for i in range(b_ids.size()):
		var id := b_ids[i]
		var hp_i := clampi(int(round(b_hp[i] * 2.0)), 0, 65535)
		var mhp_i := clampi(int(round(b_mhp[i] * 2.0)), 0, 65535)
		var prog_i := clampi(int(round(clampf(b_prog[i], 0.0, 1.0) * 10000.0)), 0, 65535)
		var food_i := clampi(int(round(b_food[i])), 0, 65535) if i < b_food.size() else 0
		var mfood_i := clampi(int(round(b_mfood[i])), 0, 65535) if i < b_mfood.size() else 0
		var sig: Array = [hp_i, mhp_i, prog_i, b_flags[i], b_teams[i], food_i, mfood_i]
		b_seen[id] = sig
		if is_keyframe or not _prev_bldgs.has(id) or _prev_bldgs[id] != sig:
			b_changed.append(i)

	var b_rm := PackedInt32Array()
	if not is_keyframe:
		for old_id in _prev_bldgs.keys():
			if not b_seen.has(old_id):
				b_rm.append(int(old_id))
	_prev_bldgs = b_seen

	var b_bin := PackedByteArray()
	b_bin.resize(b_changed.size() * BLDG_STRIDE)
	for out_i in range(b_changed.size()):
		var i := b_changed[out_i]
		var o := out_i * BLDG_STRIDE
		var p := b_pos[i]
		var food_i := clampi(int(round(b_food[i])), 0, 65535) if i < b_food.size() else 0
		var mfood_i := clampi(int(round(b_mfood[i])), 0, 65535) if i < b_mfood.size() else 0
		b_bin.encode_s32(o + 0, b_ids[i])
		b_bin[o + 4] = b_kinds[i] & 0xFF
		b_bin[o + 5] = b_teams[i] & 0xFF
		b_bin[o + 6] = b_flags[i] & 0xFF
		b_bin[o + 7] = 0
		b_bin.encode_s16(o + 8, clampi(int(round(p.x * 100.0)), -32767, 32767))
		b_bin.encode_s16(o + 10, clampi(int(round(p.y * 100.0)), -32767, 32767))
		b_bin.encode_s16(o + 12, clampi(int(round(p.z * 100.0)), -32767, 32767))
		b_bin.encode_s16(o + 14, clampi(int(round(wrapf(b_rot[i], -PI, PI) * 10000.0)), -32767, 32767))
		b_bin.encode_u16(o + 16, clampi(int(round(b_hp[i] * 2.0)), 0, 65535))
		b_bin.encode_u16(o + 18, clampi(int(round(b_mhp[i] * 2.0)), 0, 65535))
		b_bin.encode_u16(o + 20, clampi(int(round(clampf(b_prog[i], 0.0, 1.0) * 10000.0)), 0, 65535))
		b_bin.encode_u16(o + 22, food_i)
		b_bin.encode_u16(o + 24, mfood_i)

	# --- RESOURCES DELTA ---
	var r_ids: PackedInt32Array = snap.get("res_ids", PackedInt32Array())
	var r_kinds: PackedInt32Array = snap.get("res_kinds", PackedInt32Array())
	var r_pos: PackedVector3Array = snap.get("res_positions", PackedVector3Array())
	var r_rot: PackedFloat32Array = snap.get("res_rotations", PackedFloat32Array())
	var r_scales: PackedFloat32Array = snap.get("res_scales", PackedFloat32Array())
	var r_amts: PackedFloat32Array = snap.get("res_amounts", PackedFloat32Array())
	var r_fall: PackedFloat32Array = snap.get("res_fall", PackedFloat32Array())

	var r_seen: Dictionary = {}
	var r_changed := PackedInt32Array()
	for i in range(r_ids.size()):
		var id := r_ids[i]
		var amt_i := clampi(int(round(r_amts[i])), 0, 65535)
		var fall_i := clampi(int(round(clampf(r_fall[i], 0.0, 1.0) * 10000.0)), 0, 65535)
		var sig: int = (amt_i << 16) | fall_i
		r_seen[id] = sig
		if is_keyframe or not _prev_res.has(id) or int(_prev_res[id]) != sig:
			r_changed.append(i)

	var r_rm := PackedInt32Array()
	if not is_keyframe:
		for old_id in _prev_res.keys():
			if not r_seen.has(old_id):
				r_rm.append(int(old_id))
	_prev_res = r_seen

	var r_bin := PackedByteArray()
	r_bin.resize(r_changed.size() * RES_STRIDE)
	for out_i in range(r_changed.size()):
		var i := r_changed[out_i]
		var o := out_i * RES_STRIDE
		var p := r_pos[i]
		r_bin.encode_s32(o + 0, r_ids[i])
		r_bin[o + 4] = r_kinds[i] & 0xFF
		r_bin[o + 5] = clampi(int(round(r_scales[i] * 50.0)), 0, 255)
		r_bin.encode_s16(o + 6, clampi(int(round(p.x * 100.0)), -32767, 32767))
		r_bin.encode_s16(o + 8, clampi(int(round(p.y * 100.0)), -32767, 32767))
		r_bin.encode_s16(o + 10, clampi(int(round(p.z * 100.0)), -32767, 32767))
		r_bin.encode_s16(o + 12, clampi(int(round(wrapf(r_rot[i], -PI, PI) * 10000.0)), -32767, 32767))
		r_bin.encode_u16(o + 14, clampi(int(round(r_amts[i])), 0, 65535))
		r_bin.encode_u16(o + 16, clampi(int(round(clampf(r_fall[i], 0.0, 1.0) * 10000.0)), 0, 65535))

	# --- ANIMALS DELTA ---
	var a_ids: PackedInt32Array = snap.get("animal_ids", PackedInt32Array())
	var a_kinds: PackedInt32Array = snap.get("animal_kinds", PackedInt32Array())
	var a_pos: PackedVector3Array = snap.get("animal_positions", PackedVector3Array())
	var a_rot: PackedFloat32Array = snap.get("animal_rotations", PackedFloat32Array())
	var a_hp: PackedFloat32Array = snap.get("animal_hp", PackedFloat32Array())
	var a_mhp: PackedFloat32Array = snap.get("animal_max_hp", PackedFloat32Array())
	var a_anims: PackedInt32Array = snap.get("animal_anims", PackedInt32Array())

	var a_seen: Dictionary = {}
	var a_changed := PackedInt32Array()
	for i in range(a_ids.size()):
		var id := a_ids[i]
		var p := a_pos[i]
		var x_cm := clampi(int(round(p.x * 100.0)), -32767, 32767)
		var y_cm := clampi(int(round(p.y * 100.0)), -32767, 32767)
		var z_cm := clampi(int(round(p.z * 100.0)), -32767, 32767)
		var rot_i := clampi(int(round(wrapf(a_rot[i], -PI, PI) * 10000.0)), -32767, 32767)
		var hp_i := clampi(int(round(a_hp[i] * 2.0)), 0, 65535)
		var sig: Array = [x_cm, y_cm, z_cm, rot_i, hp_i, a_anims[i]]
		a_seen[id] = sig
		if is_keyframe or not _prev_animals.has(id) or _prev_animals[id] != sig:
			a_changed.append(i)

	var a_rm := PackedInt32Array()
	if not is_keyframe:
		for old_id in _prev_animals.keys():
			if not a_seen.has(old_id):
				a_rm.append(int(old_id))
	_prev_animals = a_seen

	var a_bin := PackedByteArray()
	a_bin.resize(a_changed.size() * ANIMAL_STRIDE)
	for out_i in range(a_changed.size()):
		var i := a_changed[out_i]
		var o := out_i * ANIMAL_STRIDE
		var p := a_pos[i]
		a_bin.encode_s32(o + 0, a_ids[i])
		a_bin[o + 4] = a_kinds[i] & 0xFF
		a_bin[o + 5] = a_anims[i] & 0xFF
		a_bin.encode_s16(o + 6, clampi(int(round(p.x * 100.0)), -32767, 32767))
		a_bin.encode_s16(o + 8, clampi(int(round(p.y * 100.0)), -32767, 32767))
		a_bin.encode_s16(o + 10, clampi(int(round(p.z * 100.0)), -32767, 32767))
		a_bin.encode_s16(o + 12, clampi(int(round(wrapf(a_rot[i], -PI, PI) * 10000.0)), -32767, 32767))
		a_bin.encode_u16(o + 14, clampi(int(round(a_hp[i] * 2.0)), 0, 65535))
		a_bin.encode_u16(o + 16, clampi(int(round(a_mhp[i] * 2.0)), 0, 65535))

	# --- PROJECTILES ---
	var p_ids: PackedInt32Array = snap.get("proj_ids", PackedInt32Array())
	var p_kinds: PackedInt32Array = snap.get("proj_kinds", PackedInt32Array())
	var p_teams: PackedInt32Array = snap.get("proj_teams", PackedInt32Array())
	var p_pos: PackedVector3Array = snap.get("proj_positions", PackedVector3Array())
	var p_tgt: PackedVector3Array = snap.get("proj_targets", PackedVector3Array())
	var p_prog: PackedFloat32Array = snap.get("proj_progress", PackedFloat32Array())
	var p_bin := PackedByteArray()
	p_bin.resize(p_ids.size() * PROJ_STRIDE)
	for i in range(p_ids.size()):
		var o := i * PROJ_STRIDE
		var pp := p_pos[i]
		var pt := p_tgt[i]
		p_bin.encode_s32(o + 0, p_ids[i])
		p_bin[o + 4] = p_kinds[i] & 0xFF
		p_bin[o + 5] = p_teams[i] & 0xFF
		p_bin.encode_s16(o + 6, clampi(int(round(pp.x * 100.0)), -32767, 32767))
		p_bin.encode_s16(o + 8, clampi(int(round(pp.y * 100.0)), -32767, 32767))
		p_bin.encode_s16(o + 10, clampi(int(round(pp.z * 100.0)), -32767, 32767))
		p_bin.encode_s16(o + 12, clampi(int(round(pt.x * 100.0)), -32767, 32767))
		p_bin.encode_s16(o + 14, clampi(int(round(pt.y * 100.0)), -32767, 32767))
		p_bin.encode_s16(o + 16, clampi(int(round(pt.z * 100.0)), -32767, 32767))
		p_bin.encode_u16(o + 18, clampi(int(round(clampf(p_prog[i], 0.0, 1.0) * 10000.0)), 0, 65535))

	var pkt := {
		"seq": _snap_seq,
		"kf": is_keyframe,
		"tk": int(snap.get("tick", 0)),
		"el": snappedf(float(snap.get("elapsed", 0.0)), 0.01),
		"pa": bool(snap.get("paused", false)),
		"gs": float(snap.get("game_speed", 1.0)),
		"ai": bool(snap.get("ai_enabled", false)),
		"dp": bool(snap.get("diplomacy_mode", false)),
		"wn": int(snap.get("winner", -1)),
		"wa": int(snap.get("winning_alliance_id", -1)),
		"wt": int(snap.get("winning_teams_mask", 0)),
		"svt": int(snap.get("sacred_victory_team", -1)),
		"svtm": snappedf(float(snap.get("sacred_victory_timer", 0.0)), 0.05),
		"vr": str(snap.get("victory_reason", "")),
		"pc": int(snap.get("player_count", 2)),
		"fv": fog_ver,
		"sp": snappedf(float(snap.get("sunmo_peace_timer", 0.0)), 0.05),
		"spc": int(snap.get("sunmo_peace_caster_team", -1)),
		"sqp": int(snap.get("samurai_quest_phase", 0)),
		"eqp": int(snap.get("edoia_quest_phase", 0)),
		"sm": snappedf(float(snap.get("sim_ms", 0.0)), 0.01),
		"u": u_bin,
		"ur": u_rm,
		"b": b_bin,
		"br": b_rm,
		"r": r_bin,
		"rr": r_rm,
		"a": a_bin,
		"ar": a_rm,
		"pr": p_bin,
		"pl": _normalize_players_array(snap.get("players", [])),
		"lf": snap.get("lava_fissures", []),
		"ss": snap.get("solar_suns", []),
		"tw": snap.get("tsunami_waves", []),
		"bz": snap.get("blizzard_zones", []),
		"tr": snap.get("treasures", []),
	}

	var has_state_critical := pause_or_speed_changed
	var sacred_raw: Variant = snap.get("sacred_sites", [])
	var sacred_arr: Array = sacred_raw if sacred_raw is Array else []
	var sc_sig := _build_sacred_sites_sig(sacred_arr)
	if is_keyframe or sc_sig != _prev_sacred_sig:
		_prev_sacred_sig = sc_sig
		pkt["sc"] = sacred_arr
		has_state_critical = true

	var solar_raw: Variant = snap.get("solar_reveals", [])
	var solar_arr: Array = solar_raw if solar_raw is Array else []
	var sr_sig := _build_solar_reveals_sig(solar_arr)
	if is_keyframe or sr_sig != _prev_solar_sig:
		_prev_solar_sig = sr_sig
		pkt["sr"] = solar_arr
		has_state_critical = true

	# Strictly per-team quest dialogs ("td"), Neutral Enterprises ("ne"), stealthy Quest Hints ("qh"),
	# and building->enterprise map ("be") — delta-gated on change or keyframe so bandwidth stays tiny!
	var td_raw: Variant = snap.get("team_dialogs", {})
	var td_dict: Dictionary = td_raw if td_raw is Dictionary else {}
	var td_sig := _build_team_dialogs_sig(td_dict)
	if is_keyframe or td_sig != _prev_team_dialogs_sig:
		_prev_team_dialogs_sig = td_sig
		pkt["td"] = td_dict
		has_state_critical = true

	var ne_raw: Variant = snap.get("enterprises", [])
	var ne_arr: Array = ne_raw if ne_raw is Array else []
	var ne_sig := _build_enterprises_sig(ne_arr)
	if is_keyframe or ne_sig != _prev_enterprises_sig:
		_prev_enterprises_sig = ne_sig
		pkt["ne"] = ne_arr
		has_state_critical = true

	var qh_raw: Variant = snap.get("quest_hints", [])
	var qh_arr: Array = qh_raw if qh_raw is Array else []
	var qh_sig := _build_quest_hints_sig(qh_arr)
	if is_keyframe or qh_sig != _prev_quest_hints_sig:
		_prev_quest_hints_sig = qh_sig
		pkt["qh"] = qh_arr
		has_state_critical = true

	var b_ent_arr: PackedInt32Array = snap.get("bldg_enterprise_ids", PackedInt32Array())
	var be_pair := _build_bldg_ent_map_and_sig(b_ids, b_ent_arr)
	var be_sig: String = str(be_pair["sig"])
	if is_keyframe or be_sig != _prev_bldg_ent_sig:
		_prev_bldg_ent_sig = be_sig
		pkt["be"] = be_pair["map"]
		has_state_critical = true

	# Also bundle C# WorldSnapshotCodec binary delta/keyframe so Client SimBridge
	# GetHudState() / GetSacredSites() / GetSolarRevealBeacons() stay 100% live!
	if _sim_bridge != null:
		var ws_bin := PackedByteArray()
		if is_keyframe and _sim_bridge.has_method("SerializeWorldSnapshot"):
			ws_bin = _sim_bridge.SerializeWorldSnapshot()
		elif _sim_bridge.has_method("SerializeWorldSnapshotDelta"):
			ws_bin = _sim_bridge.SerializeWorldSnapshotDelta()
		if not ws_bin.is_empty():
			pkt["ws"] = ws_bin

	if not events.is_empty():
		pkt["ev"] = events
	if not fog_payload.is_empty():
		pkt["fg"] = fog_payload

	var has_removals := (not u_rm.is_empty()) or (not b_rm.is_empty()) or (not r_rm.is_empty()) or (not a_rm.is_empty())
	return {"pkt": pkt, "has_removals": has_removals, "has_state_critical": has_state_critical}


func _handle_incoming_state_sync(msg: Dictionary) -> void:
	if _role != "client":
		return
	var b64 := str(msg.get("b64", ""))
	var raw_len := int(msg.get("raw_len", 0))
	if b64.is_empty() or raw_len <= 0 or raw_len > 16 * 1024 * 1024:
		return

	total_snapshot_bytes_rx += b64.length() + 96
	var comp := Marshalls.base64_to_raw(b64)
	if comp.is_empty():
		return
	var raw := comp.decompress(raw_len, FileAccess.COMPRESSION_FASTLZ)
	if raw.is_empty():
		return
	var dec: Variant = bytes_to_var(raw)
	if not (dec is Dictionary):
		return
	var pkt: Dictionary = dec

	# Process bundled reliable VFX/Audio events first
	if pkt.has("ev"):
		var evs: Variant = pkt.get("ev", [])
		if evs is Array and not (evs as Array).is_empty():
			_pending_remote_events.append_array(evs)
			remote_events_received.emit(evs)

	# Process bundled per-team RLE Fog-of-War for our local_team
	if pkt.has("fg"):
		var fg_map: Variant = pkt.get("fg", {})
		if fg_map is Dictionary and (fg_map as Dictionary).has(local_team):
			var rle: PackedByteArray = fg_map[local_team]
			if not rle.is_empty():
				var decoded := _decode_fog_rle_gd(rle)
				if not decoded.is_empty():
					var fver := int(pkt.get("fv", latest_remote_fog_version + 1))
					latest_remote_fog = decoded
					latest_remote_fog_version = fver
					fog_updates_received += 1
					if _sim_bridge != null and _sim_bridge.has_method("ApplyClientFogRle"):
						_sim_bridge.ApplyClientFogRle(rle)
					remote_fog_received.emit(fver, decoded)

	var seq := int(pkt.get("seq", -1))
	if seq <= _client_last_seq:
		return
	var is_kf := bool(pkt.get("kf", false))
	if not is_kf and not _client_has_keyframe:
		_send_json({"type": "request_keyframe"})
		return

	_client_last_seq = seq
	if is_kf:
		_client_has_keyframe = true
		_client_units.clear()
		_client_bldgs.clear()
		_client_res.clear()
		_client_animals.clear()
		keyframes_received += 1
	else:
		deltas_received += 1

	# Apply C# WorldSnapshotCodec binary state in strict seq order so Client SimBridge
	# GetHudState() / GetSacredSites() / GetSolarRevealBeacons() mirror authoritative Host state!
	if pkt.has("ws") and _sim_bridge != null and _sim_bridge.has_method("ApplyWorldSnapshot"):
		var ws_raw: Variant = pkt.get("ws", PackedByteArray())
		if ws_raw is PackedByteArray and not (ws_raw as PackedByteArray).is_empty():
			var applied: bool = bool(_sim_bridge.ApplyWorldSnapshot(ws_raw))
			if not applied:
				_send_json({"type": "request_keyframe"})

	if pkt.has("sc"):
		var sc_raw: Variant = pkt.get("sc", [])
		if sc_raw is Array:
			_client_sacred_sites = sc_raw
	if pkt.has("sr"):
		var sr_raw: Variant = pkt.get("sr", [])
		if sr_raw is Array:
			_client_solar_reveals = sr_raw
	if pkt.has("td"):
		var td_raw: Variant = pkt.get("td", {})
		if td_raw is Dictionary:
			_client_team_dialogs = td_raw
	if pkt.has("ne"):
		var ne_raw: Variant = pkt.get("ne", [])
		if ne_raw is Array:
			_client_enterprises = ne_raw
	if pkt.has("qh"):
		var qh_raw: Variant = pkt.get("qh", [])
		if qh_raw is Array:
			_client_quest_hints = qh_raw
	if pkt.has("be"):
		var be_raw: Variant = pkt.get("be", {})
		if be_raw is Dictionary:
			_client_bldg_ent_map = be_raw
	_client_sunmo_caster_team = int(pkt.get("spc", _client_sunmo_caster_team))
	_client_samurai_quest_phase = int(pkt.get("sqp", _client_samurai_quest_phase))
	_client_edoia_quest_phase = int(pkt.get("eqp", _client_edoia_quest_phase))
	_client_sacred_victory_team = int(pkt.get("svt", _client_sacred_victory_team))
	_client_sacred_victory_timer = float(pkt.get("svtm", _client_sacred_victory_timer))
	_client_victory_reason = str(pkt.get("vr", _client_victory_reason))

	# Units
	var u_rm: PackedInt32Array = pkt.get("ur", PackedInt32Array())
	for rid in u_rm:
		_client_units.erase(rid)
	var u_bin: PackedByteArray = pkt.get("u", PackedByteArray())
	var u_cnt := int(u_bin.size() / UNIT_STRIDE)
	for i in range(u_cnt):
		var o := i * UNIT_STRIDE
		var id := u_bin.decode_s32(o + 0)
		_client_units[id] = [
			id,
			int(u_bin[o + 4]),
			int(u_bin[o + 5]),
			Vector3(u_bin.decode_s16(o + 12) * 0.01, u_bin.decode_s16(o + 14) * 0.01, u_bin.decode_s16(o + 16) * 0.01),
			u_bin.decode_s16(o + 18) * 0.0001,
			u_bin.decode_u16(o + 20) * 0.5,
			u_bin.decode_u16(o + 22) * 0.5,
			int(u_bin[o + 6]),
			u_bin.decode_u16(o + 24) * 0.01,
			u_bin.decode_s32(o + 26),
			int(u_bin[o + 7]),
			u_bin.decode_u16(o + 30) * 0.25,
			u_bin.decode_u16(o + 32) * 0.25,
			u_bin.decode_s32(o + 34),
			u_bin.decode_u16(o + 38) * 0.0001,
			u_bin.decode_s32(o + 40),
			int(u_bin[o + 8]),
			int(u_bin[o + 9]),
			int(u_bin[o + 10]),
		]

	# Buildings (including finite rice-farm food_remaining & max_food)
	var b_rm: PackedInt32Array = pkt.get("br", PackedInt32Array())
	for rid in b_rm:
		_client_bldgs.erase(rid)
	var b_bin: PackedByteArray = pkt.get("b", PackedByteArray())
	var b_cnt := int(b_bin.size() / BLDG_STRIDE)
	for i in range(b_cnt):
		var o := i * BLDG_STRIDE
		var id := b_bin.decode_s32(o + 0)
		_client_bldgs[id] = [
			id,
			int(b_bin[o + 4]),
			int(b_bin[o + 5]),
			Vector3(b_bin.decode_s16(o + 8) * 0.01, b_bin.decode_s16(o + 10) * 0.01, b_bin.decode_s16(o + 12) * 0.01),
			b_bin.decode_s16(o + 14) * 0.0001,
			b_bin.decode_u16(o + 16) * 0.5,
			b_bin.decode_u16(o + 18) * 0.5,
			b_bin.decode_u16(o + 20) * 0.0001,
			int(b_bin[o + 6]),
			float(b_bin.decode_u16(o + 22)),
			float(b_bin.decode_u16(o + 24)),
		]

	# Resources
	var r_rm: PackedInt32Array = pkt.get("rr", PackedInt32Array())
	for rid in r_rm:
		_client_res.erase(rid)
	var r_bin: PackedByteArray = pkt.get("r", PackedByteArray())
	var r_cnt := int(r_bin.size() / RES_STRIDE)
	for i in range(r_cnt):
		var o := i * RES_STRIDE
		var id := r_bin.decode_s32(o + 0)
		_client_res[id] = [
			id,
			int(r_bin[o + 4]),
			Vector3(r_bin.decode_s16(o + 6) * 0.01, r_bin.decode_s16(o + 8) * 0.01, r_bin.decode_s16(o + 10) * 0.01),
			r_bin.decode_s16(o + 12) * 0.0001,
			float(r_bin[o + 5]) * 0.02,
			float(r_bin.decode_u16(o + 14)),
			r_bin.decode_u16(o + 16) * 0.0001,
		]

	# Animals
	var a_rm: PackedInt32Array = pkt.get("ar", PackedInt32Array())
	for rid in a_rm:
		_client_animals.erase(rid)
	var a_bin: PackedByteArray = pkt.get("a", PackedByteArray())
	var a_cnt := int(a_bin.size() / ANIMAL_STRIDE)
	for i in range(a_cnt):
		var o := i * ANIMAL_STRIDE
		var id := a_bin.decode_s32(o + 0)
		_client_animals[id] = [
			id,
			int(a_bin[o + 4]),
			Vector3(a_bin.decode_s16(o + 6) * 0.01, a_bin.decode_s16(o + 8) * 0.01, a_bin.decode_s16(o + 10) * 0.01),
			a_bin.decode_s16(o + 12) * 0.0001,
			a_bin.decode_u16(o + 14) * 0.5,
			a_bin.decode_u16(o + 16) * 0.5,
			int(a_bin[o + 5]),
		]

	var snap := _materialize_client_snapshot(pkt)
	latest_remote_snapshot = snap
	snapshots_received += 1
	remote_snapshot_received.emit(snap)


func _materialize_client_snapshot(pkt: Dictionary) -> Dictionary:
	var u_total := _client_units.size()
	var u_ids := PackedInt32Array(); u_ids.resize(u_total)
	var u_kinds := PackedInt32Array(); u_kinds.resize(u_total)
	var u_teams := PackedInt32Array(); u_teams.resize(u_total)
	var u_pos := PackedVector3Array(); u_pos.resize(u_total)
	var u_rot := PackedFloat32Array(); u_rot.resize(u_total)
	var u_hp := PackedFloat32Array(); u_hp.resize(u_total)
	var u_mhp := PackedFloat32Array(); u_mhp.resize(u_total)
	var u_anims := PackedInt32Array(); u_anims.resize(u_total)
	var u_anim_t := PackedFloat32Array(); u_anim_t.resize(u_total)
	var u_flags := PackedInt32Array(); u_flags.resize(u_total)
	var u_hlvl := PackedInt32Array(); u_hlvl.resize(u_total)
	var u_mana := PackedFloat32Array(); u_mana.resize(u_total)
	var u_mmana := PackedFloat32Array(); u_mmana.resize(u_total)
	var u_pid := PackedInt32Array(); u_pid.resize(u_total)
	var u_pprog := PackedFloat32Array(); u_pprog.resize(u_total)
	var u_pby := PackedInt32Array(); u_pby.resize(u_total)
	var u_stance := PackedInt32Array(); u_stance.resize(u_total)
	var u_form := PackedInt32Array(); u_form.resize(u_total)
	var u_ord := PackedInt32Array(); u_ord.resize(u_total)

	var idx := 0
	for rec in _client_units.values():
		u_ids[idx] = rec[0]
		u_kinds[idx] = rec[1]
		u_teams[idx] = rec[2]
		u_pos[idx] = rec[3]
		u_rot[idx] = rec[4]
		u_hp[idx] = rec[5]
		u_mhp[idx] = rec[6]
		u_anims[idx] = rec[7]
		u_anim_t[idx] = rec[8]
		u_flags[idx] = rec[9]
		u_hlvl[idx] = rec[10]
		u_mana[idx] = rec[11]
		u_mmana[idx] = rec[12]
		u_pid[idx] = rec[13]
		u_pprog[idx] = rec[14]
		u_pby[idx] = rec[15]
		u_stance[idx] = rec[16]
		u_form[idx] = rec[17]
		u_ord[idx] = rec[18]
		idx += 1

	var b_total := _client_bldgs.size()
	var b_ids := PackedInt32Array(); b_ids.resize(b_total)
	var b_kinds := PackedInt32Array(); b_kinds.resize(b_total)
	var b_teams := PackedInt32Array(); b_teams.resize(b_total)
	var b_pos := PackedVector3Array(); b_pos.resize(b_total)
	var b_rot := PackedFloat32Array(); b_rot.resize(b_total)
	var b_hp := PackedFloat32Array(); b_hp.resize(b_total)
	var b_mhp := PackedFloat32Array(); b_mhp.resize(b_total)
	var b_prog := PackedFloat32Array(); b_prog.resize(b_total)
	var b_flags := PackedInt32Array(); b_flags.resize(b_total)
	var b_food := PackedFloat32Array(); b_food.resize(b_total)
	var b_mfood := PackedFloat32Array(); b_mfood.resize(b_total)
	var b_ent_ids := PackedInt32Array(); b_ent_ids.resize(b_total)
	idx = 0
	for rec in _client_bldgs.values():
		var bid_i: int = int(rec[0])
		b_ids[idx] = bid_i
		b_kinds[idx] = rec[1]
		b_teams[idx] = rec[2]
		b_pos[idx] = rec[3]
		b_rot[idx] = rec[4]
		b_hp[idx] = rec[5]
		b_mhp[idx] = rec[6]
		b_prog[idx] = rec[7]
		b_flags[idx] = rec[8]
		b_food[idx] = float(rec[9]) if rec.size() > 9 else 0.0
		b_mfood[idx] = float(rec[10]) if rec.size() > 10 else 0.0
		b_ent_ids[idx] = int(_client_bldg_ent_map.get(bid_i, _client_bldg_ent_map.get(str(bid_i), -1)))
		idx += 1

	var r_total := _client_res.size()
	var r_ids := PackedInt32Array(); r_ids.resize(r_total)
	var r_kinds := PackedInt32Array(); r_kinds.resize(r_total)
	var r_pos := PackedVector3Array(); r_pos.resize(r_total)
	var r_rot := PackedFloat32Array(); r_rot.resize(r_total)
	var r_scales := PackedFloat32Array(); r_scales.resize(r_total)
	var r_amts := PackedFloat32Array(); r_amts.resize(r_total)
	var r_fall := PackedFloat32Array(); r_fall.resize(r_total)
	idx = 0
	for rec in _client_res.values():
		r_ids[idx] = rec[0]
		r_kinds[idx] = rec[1]
		r_pos[idx] = rec[2]
		r_rot[idx] = rec[3]
		r_scales[idx] = rec[4]
		r_amts[idx] = rec[5]
		r_fall[idx] = rec[6]
		idx += 1

	var a_total := _client_animals.size()
	var a_ids := PackedInt32Array(); a_ids.resize(a_total)
	var a_kinds := PackedInt32Array(); a_kinds.resize(a_total)
	var a_pos := PackedVector3Array(); a_pos.resize(a_total)
	var a_rot := PackedFloat32Array(); a_rot.resize(a_total)
	var a_hp := PackedFloat32Array(); a_hp.resize(a_total)
	var a_mhp := PackedFloat32Array(); a_mhp.resize(a_total)
	var a_anims := PackedInt32Array(); a_anims.resize(a_total)
	idx = 0
	for rec in _client_animals.values():
		a_ids[idx] = rec[0]
		a_kinds[idx] = rec[1]
		a_pos[idx] = rec[2]
		a_rot[idx] = rec[3]
		a_hp[idx] = rec[4]
		a_mhp[idx] = rec[5]
		a_anims[idx] = rec[6]
		idx += 1

	var p_bin: PackedByteArray = pkt.get("pr", PackedByteArray())
	var p_total := int(p_bin.size() / PROJ_STRIDE)
	var p_ids := PackedInt32Array(); p_ids.resize(p_total)
	var p_kinds := PackedInt32Array(); p_kinds.resize(p_total)
	var p_teams := PackedInt32Array(); p_teams.resize(p_total)
	var p_pos := PackedVector3Array(); p_pos.resize(p_total)
	var p_tgt := PackedVector3Array(); p_tgt.resize(p_total)
	var p_prog := PackedFloat32Array(); p_prog.resize(p_total)
	for i in range(p_total):
		var o := i * PROJ_STRIDE
		p_ids[i] = p_bin.decode_s32(o + 0)
		p_kinds[i] = int(p_bin[o + 4])
		p_teams[i] = int(p_bin[o + 5])
		p_pos[i] = Vector3(p_bin.decode_s16(o + 6) * 0.01, p_bin.decode_s16(o + 8) * 0.01, p_bin.decode_s16(o + 10) * 0.01)
		p_tgt[i] = Vector3(p_bin.decode_s16(o + 12) * 0.01, p_bin.decode_s16(o + 14) * 0.01, p_bin.decode_s16(o + 16) * 0.01)
		p_prog[i] = p_bin.decode_u16(o + 18) * 0.0001

	var players_norm := _normalize_players_array(pkt.get("pl", []))
	var owned_sites := 0
	var lt := maxi(0, local_team)
	var lt_allied_mask := 1 << lt
	var lt_pending_mask := 0
	var lt_has_market := false
	var lt_alliance_id := lt
	for p_item in players_norm:
		if p_item is Dictionary and int((p_item as Dictionary).get("team", -1)) == lt:
			var pd: Dictionary = p_item
			lt_allied_mask = int(pd.get("allied_mask", 1 << lt))
			lt_pending_mask = int(pd.get("pending_proposal_mask", 0))
			lt_has_market = bool(pd.get("has_market", false))
			lt_alliance_id = int(pd.get("alliance_id", lt))
			break
	for s_item in _client_sacred_sites:
		if s_item is Dictionary:
			var ot := int((s_item as Dictionary).get("owner_team", -1))
			if ot >= 0 and (ot == lt or (lt_allied_mask & (1 << ot)) != 0):
				owned_sites += 1

	# Strictly per-team dialog isolation: populate dialog_* ONLY from _client_team_dialogs[str(local_team)]!
	var lt_key := str(lt)
	var my_dlg_v: Variant = _client_team_dialogs.get(lt_key, {})
	var my_dlg: Dictionary = my_dlg_v if (my_dlg_v is Dictionary) else {}
	var has_my_dlg := not my_dlg.is_empty() and (int(my_dlg.get("id", 0)) > 0 or not str(my_dlg.get("title", "")).is_empty())
	var filtered_td: Dictionary = {}
	if has_my_dlg:
		filtered_td[lt_key] = my_dlg

	return {
		"tick": int(pkt.get("tk", 0)),
		"elapsed": float(pkt.get("el", 0.0)),
		"paused": bool(pkt.get("pa", false)),
		"game_speed": float(pkt.get("gs", 1.0)),
		"ai_enabled": bool(pkt.get("ai", false)),
		"diplomacy_mode": bool(pkt.get("dp", diplomacy_mode)),
		"winner": int(pkt.get("wn", -1)),
		"winning_alliance_id": int(pkt.get("wa", -1)),
		"winning_teams_mask": int(pkt.get("wt", 0)),
		"local_alliance_id": lt_alliance_id,
		"local_allied_mask": lt_allied_mask,
		"local_pending_proposal_mask": lt_pending_mask,
		"local_has_market": lt_has_market,
		"players_info": players_norm,
		"sacred_victory_team": _client_sacred_victory_team,
		"sacred_victory_timer": _client_sacred_victory_timer,
		"victory_reason": _client_victory_reason,
		"sacred_sites_owned": owned_sites,
		"sacred_sites_total": _client_sacred_sites.size(),
		"player_count": int(pkt.get("pc", 2)),
		"fog_version": int(pkt.get("fv", 0)),
		"sunmo_peace_timer": float(pkt.get("sp", 0.0)),
		"sunmo_peace_caster_team": _client_sunmo_caster_team,
		"samurai_quest_phase": _client_samurai_quest_phase,
		"edoia_quest_phase": _client_edoia_quest_phase,
		"sim_ms": float(pkt.get("sm", 0.0)),
		"team_dialogs": filtered_td,
		"dialog_id": int(my_dlg.get("id", 0)) if has_my_dlg else 0,
		"dialog_owner_team": int(my_dlg.get("team", lt)) if has_my_dlg else -1,
		"dialog_speaker": str(my_dlg.get("speaker", "")) if has_my_dlg else "",
		"dialog_title": str(my_dlg.get("title", "")) if has_my_dlg else "",
		"dialog_text": str(my_dlg.get("text", "")) if has_my_dlg else "",
		"dialog_quest_kind": str(my_dlg.get("quest_kind", "")) if has_my_dlg else "",
		"dialog_target_x": float(my_dlg.get("target_x", 0.0)) if has_my_dlg else 0.0,
		"dialog_target_z": float(my_dlg.get("target_z", 0.0)) if has_my_dlg else 0.0,
		"dialog_has_target": bool(my_dlg.get("has_target", false)) if has_my_dlg else false,
		"dialog_quest_id": int(my_dlg.get("quest_id", -1)) if has_my_dlg else -1,
		"dialog_accept_label": str(my_dlg.get("accept_label", "")) if has_my_dlg else "",
		"dialog_decline_label": str(my_dlg.get("decline_label", "")) if has_my_dlg else "",
		"dialog_can_accept": bool(my_dlg.get("can_accept", false)) if has_my_dlg else false,
		"unit_count": u_total,
		"unit_ids": u_ids,
		"unit_kinds": u_kinds,
		"unit_teams": u_teams,
		"unit_positions": u_pos,
		"unit_rotations": u_rot,
		"unit_hp": u_hp,
		"unit_max_hp": u_mhp,
		"unit_anims": u_anims,
		"unit_anim_times": u_anim_t,
		"unit_flags": u_flags,
		"unit_hero_levels": u_hlvl,
		"unit_hero_mana": u_mana,
		"unit_hero_max_mana": u_mmana,
		"unit_possessing_ids": u_pid,
		"unit_possess_progress": u_pprog,
		"unit_being_possessed_by": u_pby,
		"unit_stances": u_stance,
		"unit_formations": u_form,
		"unit_orders": u_ord,
		"building_count": b_total,
		"bldg_ids": b_ids,
		"bldg_kinds": b_kinds,
		"bldg_teams": b_teams,
		"bldg_positions": b_pos,
		"bldg_rotations": b_rot,
		"bldg_hp": b_hp,
		"bldg_max_hp": b_mhp,
		"bldg_progress": b_prog,
		"bldg_flags": b_flags,
		"bldg_food_remaining": b_food,
		"bldg_max_food": b_mfood,
		"bldg_enterprise_ids": b_ent_ids,
		"resource_count": r_total,
		"res_ids": r_ids,
		"res_kinds": r_kinds,
		"res_positions": r_pos,
		"res_rotations": r_rot,
		"res_scales": r_scales,
		"res_amounts": r_amts,
		"res_fall": r_fall,
		"animal_count": a_total,
		"animal_ids": a_ids,
		"animal_kinds": a_kinds,
		"animal_positions": a_pos,
		"animal_rotations": a_rot,
		"animal_hp": a_hp,
		"animal_max_hp": a_mhp,
		"animal_anims": a_anims,
		"proj_count": p_total,
		"proj_ids": p_ids,
		"proj_kinds": p_kinds,
		"proj_teams": p_teams,
		"proj_positions": p_pos,
		"proj_targets": p_tgt,
		"proj_progress": p_prog,
		"players": players_norm,
		"lava_fissures": pkt.get("lf", []),
		"solar_suns": pkt.get("ss", []),
		"tsunami_waves": pkt.get("tw", []),
		"blizzard_zones": pkt.get("bz", []),
		"treasures": pkt.get("tr", []),
		"sacred_sites": _client_sacred_sites,
		"solar_reveals": _client_solar_reveals,
		"enterprises": _client_enterprises,
		"quest_hints": _client_quest_hints,
	}


func get_client_snapshot() -> Dictionary:
	return latest_remote_snapshot


func get_sacred_sites() -> Array:
	if _role == "client":
		return _client_sacred_sites.duplicate(true)
	if _sim_bridge != null and _sim_bridge.has_method("GetSacredSites"):
		var raw: Variant = _sim_bridge.call("GetSacredSites")
		if raw is Array:
			return raw as Array
	return []


func get_solar_reveals() -> Array:
	if _role == "client":
		return _client_solar_reveals.duplicate(true)
	if _sim_bridge != null and _sim_bridge.has_method("GetSolarRevealBeacons"):
		var raw: Variant = _sim_bridge.call("GetSolarRevealBeacons")
		if raw is Array:
			return raw as Array
	return []


func get_hud_state() -> Dictionary:
	if _sim_bridge != null and _sim_bridge.has_method("GetHudState"):
		var raw: Variant = _sim_bridge.call("GetHudState")
		if raw is Dictionary and (raw as Dictionary).has("brush_cooldowns"):
			var d: Dictionary = raw as Dictionary
			if _role != "client" or int(d.get("sacred_sites_total", 0)) > 0 or _client_sacred_sites.is_empty():
				return d

	var snap: Dictionary = latest_remote_snapshot
	var lt := maxi(0, local_team)
	var lp: Dictionary = {}
	var players: Variant = snap.get("players", [])
	if players is Array:
		for p in players:
			if p is Dictionary and int((p as Dictionary).get("team", -1)) == lt:
				lp = p as Dictionary
				break
	var bloom_cd := float(lp.get("bloom_cd", 0.0))
	var thunder_cd := float(lp.get("thunder_cd", 0.0))
	var gale_cd := float(lp.get("gale_cd", 0.0))
	var sunrise_cd := float(lp.get("sunrise_cd", 0.0))
	return {
		"local_team": lt,
		"winner": int(snap.get("winner", -1)),
		"brush_cooldowns": [bloom_cd, thunder_cd, gale_cd, sunrise_cd],
		"sunrise_cd": sunrise_cd,
		"sacred_victory_team": _client_sacred_victory_team,
		"sacred_victory_timer": _client_sacred_victory_timer,
		"victory_reason": _client_victory_reason,
		"sacred_sites_owned": int(snap.get("sacred_sites_owned", 0)),
		"sacred_sites_total": _client_sacred_sites.size(),
		"spirit": float(lp.get("spirit", 0.0)),
		"max_spirit": float(lp.get("max_spirit", 150.0)),
		"age": int(lp.get("age", 1)),
	}


static func _has_critical_event(events: Array) -> bool:
	for ev in events:
		if ev is Dictionary and CRITICAL_SYNC_EVENTS.has(str((ev as Dictionary).get("type", ""))):
			return true
	return false


static func _build_sacred_sites_sig(sites: Array) -> String:
	if sites.is_empty():
		return ""
	var parts := PackedStringArray()
	for s in sites:
		if not (s is Dictionary):
			continue
		var d: Dictionary = s
		parts.append("%d:%d:%d:%d:%d" % [
			int(d.get("id", 0)),
			int(d.get("owner_team", -1)),
			int(d.get("capturing_team", -1)),
			int(round(float(d.get("progress", 0.0)) * 100.0)),
			1 if bool(d.get("contested", false)) else 0,
		])
	return "|".join(parts)


static func _build_solar_reveals_sig(reveals: Array) -> String:
	if reveals.is_empty():
		return ""
	var parts := PackedStringArray()
	for r in reveals:
		if not (r is Dictionary):
			continue
		var d: Dictionary = r
		parts.append("%d:%d:%d:%d:%d:%d" % [
			int(d.get("id", 0)),
			int(d.get("team", -1)),
			int(round(float(d.get("x", 0.0)) * 10.0)),
			int(round(float(d.get("z", 0.0)) * 10.0)),
			int(round(float(d.get("radius", 20.0)) * 10.0)),
			int(round(float(d.get("time_remaining", 0.0)) * 4.0)),
		])
	return "|".join(parts)


static func _build_team_dialogs_sig(td: Dictionary) -> String:
	if td.is_empty():
		return ""
	var parts := PackedStringArray()
	for t in range(5):
		var tk := str(t)
		if not td.has(tk):
			continue
		var dv: Variant = td[tk]
		if not (dv is Dictionary):
			continue
		var d: Dictionary = dv
		parts.append("%s:%d:%d:%d:%s" % [
			tk,
			int(d.get("id", 0)),
			int(d.get("quest_id", -1)),
			1 if bool(d.get("can_accept", false)) else 0,
			str(d.get("title", "")),
		])
	return "|".join(parts)


static func _build_enterprises_sig(ents: Array) -> String:
	if ents.is_empty():
		return ""
	var parts := PackedStringArray()
	for ev in ents:
		if not (ev is Dictionary):
			continue
		var d: Dictionary = ev
		parts.append("%d:%d:%d:%d:%d" % [
			int(d.get("id", 0)),
			int(d.get("status", 0)),
			int(d.get("allied_team", -1)),
			int(round(float(d.get("resource_remaining", 0.0)))),
			int(d.get("threats_alive", 0)),
		])
	return "|".join(parts)


static func _build_quest_hints_sig(hints: Array) -> String:
	if hints.is_empty():
		return ""
	var parts := PackedStringArray()
	for hv in hints:
		if not (hv is Dictionary):
			continue
		var d: Dictionary = hv
		parts.append("%s:%d:%d:%d:%d" % [
			str(d.get("id", "")),
			int(round(float(d.get("x", 0.0)))),
			int(round(float(d.get("z", 0.0)))),
			1 if bool(d.get("active", false)) else 0,
			1 if bool(d.get("completed", false)) else 0,
		])
	return "|".join(parts)


static func _build_bldg_ent_map_and_sig(b_ids: PackedInt32Array, b_ent_ids: PackedInt32Array) -> Dictionary:
	var m: Dictionary = {}
	var parts := PackedStringArray()
	var n := mini(b_ids.size(), b_ent_ids.size())
	for i in range(n):
		var eid := b_ent_ids[i]
		if eid >= 0:
			var bid := b_ids[i]
			m[bid] = eid
			parts.append("%d:%d" % [bid, eid])
	return { "map": m, "sig": "|".join(parts) }


static func _normalize_players_array(raw_players: Variant) -> Array:
	if not (raw_players is Array):
		return []
	var out: Array = []
	for item in (raw_players as Array):
		if not (item is Dictionary):
			continue
		var p: Dictionary = (item as Dictionary).duplicate(false)
		var b_cd := float(p.get("bloom_cd", 0.0))
		var t_cd := float(p.get("thunder_cd", 0.0))
		var g_cd := float(p.get("gale_cd", 0.0))
		var s_cd := float(p.get("sunrise_cd", 0.0))
		var raw_cds: Variant = p.get("brush_cooldowns", null)
		if raw_cds is Array and (raw_cds as Array).size() >= 4:
			var arr := raw_cds as Array
			b_cd = float(arr[0])
			t_cd = float(arr[1])
			g_cd = float(arr[2])
			s_cd = float(arr[3])
		p["sunrise_cd"] = s_cd
		p["brush_cooldowns"] = [b_cd, t_cd, g_cd, s_cd]
		out.append(p)
	return out


func pop_remote_events() -> Array:
	if _pending_remote_events.is_empty():
		return []
	var copy := _pending_remote_events.duplicate()
	_pending_remote_events.clear()
	return copy


# =============================================================================
# 5. CLIENT -> HOST AUTHORITATIVE COMMAND ROUTING (SHIFT-QUEUE + ANTI-CHEAT)
# =============================================================================

func send_game_cmd(cmd_type: String, args: Array = []) -> void:
	var low_cmd := cmd_type.strip_edges().to_lower()
	if _role == "client" and low_cmd in ["setpaused", "set_paused", "togglepause", "toggle_pause", "setgamespeed", "set_game_speed", "cmdsetrevealmap", "reveal_map"]:
		return
	if _role == "host":
		_dispatch_team_cmd(maxi(0, local_team), cmd_type, args)
	elif _role == "client" and in_game and is_cloud_connected():
		_cmd_seq += 1
		_send_json({
			"type": "net_cmd",
			"cmd": {
				"t": cmd_type,
				"a": _to_json_safe(args),
				"seq": _cmd_seq,
			},
		})


func send_cmd(cmd_name: String, args: Array = []) -> void:
	send_game_cmd(cmd_name, args)


func _handle_incoming_net_cmd(msg: Dictionary) -> void:
	if _role != "host" or not in_game or _sim_bridge == null:
		return
	var sender_team := int(msg.get("team", -1))
	if sender_team < 1 or sender_team >= MAX_SLOTS:
		return

	# Per-team 1-second rate limiter
	var now_ms := Time.get_ticks_msec()
	if now_ms - _cmd_rate_window_start >= 1000:
		_cmd_rate_window_start = now_ms
		_cmd_rate_by_team.clear()
	var cnt := int(_cmd_rate_by_team.get(sender_team, 0)) + 1
	_cmd_rate_by_team[sender_team] = cnt
	if cnt > MAX_CMDS_PER_SEC:
		return

	var cmd_v: Variant = msg.get("cmd", {})
	if not (cmd_v is Dictionary):
		return
	var cmd: Dictionary = cmd_v
	var cmd_type := str(cmd.get("t", cmd.get("kind", "")))
	var low_cmd := cmd_type.strip_edges().to_lower()
	if low_cmd in ["setpaused", "set_paused", "togglepause", "toggle_pause", "setgamespeed", "set_game_speed", "cmdsetrevealmap", "reveal_map"]:
		return
	var cmd_args: Array = cmd.get("a", []) if cmd.get("a") is Array else []
	if cmd_type.is_empty():
		return

	_dispatch_team_cmd(sender_team, cmd_type, cmd_args)


func _dispatch_team_cmd(team: int, cmd_name: String, args: Array) -> void:
	if _sim_bridge == null or team < 0 or team >= MAX_SLOTS:
		return
	var key := cmd_name.to_lower()
	match key:
		"move":
			if args.size() >= 3:
				_sim_bridge.CmdMoveForTeam(
					team,
					_to_int32_arr(args[0]),
					float(args[1]),
					float(args[2]),
					bool(args[3]) if args.size() >= 4 else false,
					bool(args[4]) if args.size() >= 5 else false
				)
		"move_formation_slots":
			if args.size() >= 4:
				if _sim_bridge.has_method("CmdMoveFormationSlotsForTeam"):
					_sim_bridge.CmdMoveFormationSlotsForTeam(
						team,
						_to_int32_arr(args[0]),
						_to_float32_arr(args[1]),
						_to_float32_arr(args[2]),
						_to_float32_arr(args[3]),
						bool(args[4]) if args.size() >= 5 else false
					)
				else:
					var xs_fb := _to_float32_arr(args[1])
					var zs_fb := _to_float32_arr(args[2])
					if not xs_fb.is_empty() and not zs_fb.is_empty():
						var cx := 0.0
						var cz := 0.0
						var n_fb := mini(xs_fb.size(), zs_fb.size())
						for i in range(n_fb):
							cx += xs_fb[i]
							cz += zs_fb[i]
						_sim_bridge.CmdMoveForTeam(team, _to_int32_arr(args[0]), cx / float(n_fb), cz / float(n_fb), false, bool(args[4]) if args.size() >= 5 else false)
		"attack_unit":
			if args.size() >= 2:
				_sim_bridge.CmdAttackUnitForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]) if args.size() >= 3 else false)
		"attack_building":
			if args.size() >= 2:
				_sim_bridge.CmdAttackBuildingForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]) if args.size() >= 3 else false)
		"hunt_animal":
			if args.size() >= 2:
				_sim_bridge.CmdHuntAnimalForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]) if args.size() >= 3 else false)
		"gather":
			if args.size() >= 2:
				_sim_bridge.CmdGatherForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]) if args.size() >= 3 else false)
		"gather_farm":
			if args.size() >= 2:
				_sim_bridge.CmdGatherFarmForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]) if args.size() >= 3 else false)
		"build":
			if args.size() >= 4:
				_sim_bridge.CmdBuildForTeam(
					team,
					_to_int32_arr(args[0]),
					str(args[1]),
					float(args[2]),
					float(args[3]),
					float(args[4]) if args.size() >= 5 else 0.0,
					bool(args[5]) if args.size() >= 6 else false
				)
		"repair":
			if args.size() >= 2:
				_sim_bridge.CmdRepairForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]) if args.size() >= 3 else false)
		"train":
			if args.size() >= 2:
				_sim_bridge.CmdTrainForTeam(team, int(args[0]), str(args[1]))
		"research":
			if args.size() >= 2:
				_sim_bridge.CmdResearchForTeam(team, int(args[0]), str(args[1]))
		"age_up":
			if args.size() >= 1:
				_sim_bridge.CmdAgeUpForTeam(team, int(args[0]))
		"cast_brush":
			if args.size() >= 3:
				var brush_key := str(args[0]).strip_edges().to_lower()
				if VALID_BRUSH_POWERS.has(brush_key):
					_sim_bridge.CmdCastBrushForTeam(team, brush_key, float(args[1]), float(args[2]))
				else:
					return
		"cast_hero_skill":
			if args.size() >= 4:
				_sim_bridge.CmdCastHeroSkillForTeam(team, int(args[0]), int(args[1]), float(args[2]), float(args[3]), int(args[4]) if args.size() >= 5 else -1)
		"pray_altar":
			if args.size() >= 1:
				_sim_bridge.CmdPrayAltarForTeam(team, int(args[0]))
		"toggle_gate_lock":
			if args.size() >= 1:
				_sim_bridge.CmdToggleGateLockForTeam(team, int(args[0]))
		"set_stance":
			if args.size() >= 2:
				_sim_bridge.CmdSetStanceForTeam(team, _to_int32_arr(args[0]), str(args[1]))
		"set_formation":
			if args.size() >= 2:
				_sim_bridge.CmdSetFormationForTeam(team, _to_int32_arr(args[0]), str(args[1]))
		"trade":
			if args.size() >= 2:
				_sim_bridge.CmdTradeForTeam(team, str(args[0]), bool(args[1]))
		"activate_stealth":
			if args.size() >= 1:
				_sim_bridge.CmdActivateStealthForTeam(team, _to_int32_arr(args[0]))
		"detonate_cart":
			if args.size() >= 1 and _sim_bridge.has_method("CmdDetonateCartForTeam"):
				_sim_bridge.call("CmdDetonateCartForTeam", team, _to_int32_arr(args[0]))
		"cast_sunmo_gift":
			_sim_bridge.CmdCastSunmoGiftForTeam(team)
		"call_town_guards":
			if _sim_bridge.has_method("CmdSummonTownGuardForTeam"):
				_sim_bridge.call("CmdSummonTownGuardForTeam", team, int(args[0]) if args.size() >= 1 else -1)
			else:
				_sim_bridge.CmdCallTownGuardsForTeam(team, int(args[0]) if args.size() >= 1 else -1)
		"summon_town_guard":
			if _sim_bridge.has_method("CmdSummonTownGuardForTeam"):
				_sim_bridge.call("CmdSummonTownGuardForTeam", team, int(args[0]) if args.size() >= 1 else -1)
			else:
				_sim_bridge.CmdCallTownGuardsForTeam(team, int(args[0]) if args.size() >= 1 else -1)
		"demolish_building":
			if args.size() >= 1 and _sim_bridge.has_method("CmdDemolishBuildingForTeam"):
				_sim_bridge.call("CmdDemolishBuildingForTeam", team, int(args[0]))
		"garrison":
			if args.size() >= 2:
				_sim_bridge.CmdGarrisonForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"ungarrison":
			if args.size() >= 1:
				_sim_bridge.CmdUngarrisonForTeam(team, int(args[0]))
		"town_bell":
			if args.size() >= 1 and _sim_bridge.has_method("CmdTownBellForTeam"):
				_sim_bridge.call("CmdTownBellForTeam", team, int(args[0]))
		"ungarrison_unit":
			if args.size() >= 2 and _sim_bridge.has_method("CmdUngarrisonUnitForTeam"):
				_sim_bridge.call("CmdUngarrisonUnitForTeam", team, int(args[0]), int(args[1]))
		"summon_squad_commander":
			if args.size() >= 1 and _sim_bridge.has_method("CmdSummonSquadCommanderForTeam"):
				_sim_bridge.call("CmdSummonSquadCommanderForTeam", team, int(args[0]))
		"summon_commander_building":
			if args.size() >= 2 and _sim_bridge.has_method("CmdSummonCommanderFromBuildingForTeam"):
				_sim_bridge.call("CmdSummonCommanderFromBuildingForTeam", team, int(args[0]), str(args[1]))
		"stop":
			if args.size() >= 1:
				_sim_bridge.CmdStopForTeam(team, _to_int32_arr(args[0]))
		"patrol":
			if args.size() >= 3:
				_sim_bridge.CmdPatrolForTeam(team, _to_int32_arr(args[0]), float(args[1]), float(args[2]))
		"set_rally_point":
			if args.size() >= 3:
				_sim_bridge.CmdSetRallyPointForTeam(team, int(args[0]), float(args[1]), float(args[2]))
		"set_rally_target":
			if args.size() >= 5 and _sim_bridge.has_method("CmdSetRallyTargetForTeam"):
				_sim_bridge.call("CmdSetRallyTargetForTeam", team, int(args[0]), float(args[1]), float(args[2]), int(args[3]), int(args[4]))
			elif args.size() >= 3:
				_sim_bridge.CmdSetRallyPointForTeam(team, int(args[0]), float(args[1]), float(args[2]))
		"dismiss_dialog":
			_sim_bridge.CmdDismissDialogForTeam(team, int(args[0]) if args.size() >= 1 else -1)
		"accept_quest":
			if args.size() >= 1:
				_sim_bridge.CmdAcceptQuestForTeam(team, int(args[0]))
		"gather_enterprise":
			if args.size() >= 3:
				_sim_bridge.CmdGatherEnterpriseForTeam(team, _to_int32_arr(args[0]), int(args[1]), bool(args[2]))
			elif args.size() >= 2:
				_sim_bridge.CmdGatherEnterpriseForTeam(team, _to_int32_arr(args[0]), int(args[1]), false)
		"send_tribute":
			if args.size() >= 3 and _sim_bridge.has_method("CmdSendTributeForTeam"):
				_sim_bridge.call("CmdSendTributeForTeam", team, int(args[0]), str(args[1]), int(args[2]))
		"dip_propose":
			if args.size() >= 1 and _sim_bridge.has_method("CmdProposeDiplomacyForTeam"):
				_sim_bridge.call("CmdProposeDiplomacyForTeam", team, int(args[0]))
		"dip_respond":
			if args.size() >= 2 and _sim_bridge.has_method("CmdRespondDiplomacyForTeam"):
				_sim_bridge.call("CmdRespondDiplomacyForTeam", team, int(args[0]), bool(args[1]))
		"dip_break":
			if args.size() >= 1 and _sim_bridge.has_method("CmdBreakDiplomacyForTeam"):
				_sim_bridge.call("CmdBreakDiplomacyForTeam", team, int(args[0]))
		"dip_cancel_attack":
			if args.size() >= 1 and _sim_bridge.has_method("CmdCancelPartnerAttackForTeam"):
				_sim_bridge.call("CmdCancelPartnerAttackForTeam", team, int(args[0]))
		_:
			push_warning("[NetworkManager] Unhandled net_cmd '%s' from team %d" % [key, team])
			return

	host_commands_received += 1
	command_routed.emit(team, key)


# =============================================================================
# 6. LIVE CLOUD PING, E2E RTT & BANDWIDTH TELEMETRY
# =============================================================================

func _send_ping_probes() -> void:
	if not is_cloud_connected():
		return
	var now_ms := Time.get_ticks_msec()
	_send_json({"type": "net_ping", "t": now_ms})
	if _role == "client" and not room_code.is_empty():
		_send_json({"type": "e2e_ping", "t": now_ms})


func _record_rtt_sample(sample_ms: float) -> void:
	if _prev_rtt_ms >= 0.0:
		var dj := absf(sample_ms - _prev_rtt_ms)
		jitter_ms = jitter_ms * 0.75 + dj * 0.25 if jitter_ms > 0.0 else dj
	_prev_rtt_ms = sample_ms
	rtt_ms = sample_ms if rtt_ms <= 0.0 else (rtt_ms * 0.65 + sample_ms * 0.35)
	_rtt_samples.append(sample_ms)
	if _rtt_samples.size() > 60:
		_rtt_samples.remove_at(0)


func _sync_slot_pings_from_table() -> void:
	for s in slots:
		var t := int(s.get("team", -1))
		if bool(s.get("is_host", false)):
			s["ping_ms"] = cloud_ping_ms
		elif peer_pings.has(t):
			s["ping_ms"] = int(peer_pings[t])


func get_avg_rtt_ms() -> float:
	if _rtt_samples.is_empty():
		return rtt_ms
	var sum := 0.0
	for v in _rtt_samples:
		sum += v
	return sum / float(_rtt_samples.size())


func get_avg_snapshot_kbps() -> float:
	if _match_start_usec <= 0:
		return tx_kbps if _role == "host" else rx_kbps
	var elapsed := float(Time.get_ticks_usec() - _match_start_usec) * 0.000001
	if elapsed <= 0.05:
		return tx_kbps if _role == "host" else rx_kbps
	var bytes := total_snapshot_bytes_tx if _role == "host" else total_snapshot_bytes_rx
	return (float(bytes) / 1024.0) / elapsed


func get_quality_label(p_rtt: float) -> String:
	if p_rtt < 55.0:
		return "Отлично"
	if p_rtt < 110.0:
		return "Хорошо"
	if p_rtt < 180.0:
		return "Средне"
	return "Высокий пинг"


func get_quality_color(p_rtt: float) -> Color:
	if p_rtt < 55.0:
		return Color(0.28, 0.86, 0.50)
	if p_rtt < 110.0:
		return Color(0.64, 0.86, 0.34)
	if p_rtt < 180.0:
		return Color(0.92, 0.68, 0.24)
	return Color(0.90, 0.30, 0.26)


func get_network_telemetry() -> Dictionary:
	var display_rtt := rtt_ms if rtt_ms > 0.0 else float(cloud_ping_ms)
	var avg_r := get_avg_rtt_ms()
	if avg_r <= 0.0:
		avg_r = display_rtt
	return {
		"connected": _connected_to_cloud,
		"connected_to_cloud": _connected_to_cloud,
		"primary_label": "Render Cloud",
		"server_url": server_url,
		"room_code": room_code,
		"role": _role,
		"is_host": _role == "host",
		"is_client": _role == "client",
		"in_game": in_game,
		"local_team": local_team,
		"cloud_ping_ms": cloud_ping_ms,
		"e2e_ping_ms": e2e_ping_ms,
		"rtt_ms": snappedf(display_rtt, 0.1),
		"avg_rtt_ms": snappedf(avg_r, 0.1),
		"jitter_ms": snappedf(jitter_ms, 0.1),
		"tx_kbps": snappedf(tx_kbps, 0.1),
		"rx_kbps": snappedf(rx_kbps, 0.1),
		"avg_snap_kbps": snappedf(get_avg_snapshot_kbps(), 0.2),
		"quality_label": get_quality_label(display_rtt),
		"quality_color": get_quality_color(display_rtt),
		"peer_pings": peer_pings.duplicate(),
		"snapshots_sent": snapshots_sent,
		"snapshots_received": snapshots_received,
		"keyframes_received": keyframes_received,
		"deltas_received": deltas_received,
		"fog_updates_received": fog_updates_received,
		"commands_routed": host_commands_received,
		"total_bytes_tx": total_bytes_tx,
		"total_bytes_rx": total_bytes_rx,
	}


# =============================================================================
# 7. QUERIES & INTERNAL HELPERS
# =============================================================================

func get_local_team() -> int:
	return local_team


func is_multiplayer_active() -> bool:
	return _role == "host" or _role == "client"


func is_net_host() -> bool:
	return _role == "host"


func is_net_client() -> bool:
	return _role == "client"


func is_in_game() -> bool:
	return in_game and is_multiplayer_active()


func get_pending_match_init() -> Dictionary:
	return _pending_match_init


func _send_or_queue(payload: Dictionary) -> void:
	var txt := JSON.stringify(payload)
	if is_cloud_connected():
		_ws.send_text(txt)
		_record_tx(txt.length(), false)
	else:
		_pending_tx.append(txt)
		if _ws == null:
			connect_cloud(server_url)


func _send_json(payload: Dictionary) -> void:
	if not is_cloud_connected():
		return
	var txt := JSON.stringify(payload)
	_ws.send_text(txt)
	_record_tx(txt.length(), false)


func _flush_pending_tx() -> void:
	if not is_cloud_connected() or _pending_tx.is_empty():
		return
	var queue := _pending_tx.duplicate()
	_pending_tx.clear()
	for txt in queue:
		_ws.send_text(txt)
		_record_tx(txt.length(), false)


func _append_and_emit_chat(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	chat_history.append({
		"sender": sender_name,
		"team": sender_team,
		"text": text,
		"time": ts,
	})
	if chat_history.size() > 100:
		chat_history.remove_at(0)
	chat_message_received.emit(sender_name, sender_team, text, ts)


func _set_conn_state(state: String, detail: String) -> void:
	_conn_state = state
	connection_state_changed.emit(state, detail)


func _emit_lobby_state() -> void:
	lobby_state_changed.emit(get_lobby_state())


func _emit_error(msg: String) -> void:
	network_error.emit(msg)


func _reset_session_state(keep_cloud_connected: bool) -> void:
	_role = "none"
	room_code = ""
	local_team = -1
	in_game = false
	diplomacy_mode = false
	team_alliances = PackedInt32Array([0, 1, 2, 3, 4, 5])
	_pending_join_civ = ""
	_sim_bridge = null
	_pending_match_init = {}
	_reset_net_counters()
	_reset_slots()
	_conn_state = "connected" if (keep_cloud_connected and _connected_to_cloud) else "offline"


func _reset_slots() -> void:
	slots.clear()
	var cnt := maxi(player_count, MAX_SLOTS)
	for i in range(cnt):
		slots.append({
			"team": i,
			"name": "Сёгун-Хост" if i == 0 else ("ИИ Клан %d" % (i + 1) if ai_bots_enabled else "Пустой слот (без ИИ)"),
			"civ": DEFAULT_CIVS[i % DEFAULT_CIVS.size()],
			"is_human": false,
			"is_host": false,
			"connected": false,
			"is_ai": i > 0 and ai_bots_enabled,
			"ai_enabled": ai_bots_enabled,
			"enabled": i == 0 or ai_bots_enabled,
			"ready": false,
			"ping_ms": 0,
		})


func _reset_net_counters() -> void:
	_reset_match_replication_state()
	_ping_accum = 0.0
	_bw_accum = 0.0
	_bytes_tx_window = 0
	_bytes_rx_window = 0
	total_bytes_tx = 0
	total_bytes_rx = 0
	tx_kbps = 0.0
	rx_kbps = 0.0
	e2e_ping_ms = 0
	local_ping_ms = 0
	rtt_ms = 0.0
	jitter_ms = 0.0
	_prev_rtt_ms = -1.0
	_rtt_samples.clear()
	peer_pings.clear()


func _reset_match_replication_state() -> void:
	_snap_accum = 0.0
	_snap_seq = 0
	_force_next_keyframe = true
	_last_sent_fog_version = -1
	_last_sent_winner = -1
	_last_sent_sacred_victory_team = -1
	_last_sent_victory_reason = ""
	_last_sent_paused = false
	_last_sent_game_speed = 1.0
	_prev_sacred_sig = ""
	_prev_solar_sig = ""
	_prev_team_dialogs_sig = ""
	_prev_enterprises_sig = ""
	_prev_quest_hints_sig = ""
	_prev_bldg_ent_sig = ""
	_prev_units.clear()
	_prev_bldgs.clear()
	_prev_res.clear()
	_prev_animals.clear()
	_cmd_rate_window_start = 0
	_cmd_rate_by_team.clear()
	_cmd_seq = 0
	host_commands_received = 0
	snapshots_sent = 0
	total_snapshot_bytes_tx = 0
	total_snapshot_bytes_rx = 0
	_match_start_usec = Time.get_ticks_usec() if in_game else 0
	_client_has_keyframe = false
	_client_last_seq = -1
	_client_units.clear()
	_client_bldgs.clear()
	_client_res.clear()
	_client_animals.clear()
	_client_sacred_sites.clear()
	_client_solar_reveals.clear()
	_client_team_dialogs.clear()
	_client_enterprises.clear()
	_client_quest_hints.clear()
	_client_bldg_ent_map.clear()
	_client_sunmo_caster_team = -1
	_client_samurai_quest_phase = 0
	_client_edoia_quest_phase = 0
	_client_sacred_victory_team = -1
	_client_sacred_victory_timer = 0.0
	_client_victory_reason = ""
	_client_keyframe_wait_sec = 0.0
	latest_remote_snapshot = {}
	latest_remote_fog = PackedByteArray()
	latest_remote_fog_version = -1
	_pending_remote_events.clear()
	snapshots_received = 0
	keyframes_received = 0
	deltas_received = 0
	fog_updates_received = 0


func _record_tx(byte_count: int, is_snapshot: bool) -> void:
	_bytes_tx_window += byte_count
	total_bytes_tx += byte_count
	if is_snapshot:
		total_snapshot_bytes_tx += byte_count


func _record_rx(byte_count: int, is_snapshot: bool) -> void:
	_bytes_rx_window += byte_count
	total_bytes_rx += byte_count
	if is_snapshot:
		total_snapshot_bytes_rx += byte_count


static func _generate_godot_room_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var word: String = SAMURAI_CODE_WORDS[rng.randi_range(0, SAMURAI_CODE_WORDS.size() - 1)]
	var num := rng.randi_range(10, 99)
	return "GD-%s%d" % [word, num]


static func _sanitize_room_code(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		var code := ch.unicode_at(0)
		var is_alpha := code >= 65 and code <= 90
		var is_digit := code >= 48 and code <= 57
		if is_alpha or is_digit or ch == "-" or ch == "_":
			out += ch
			if out.length() >= 12:
				break
	return out


static func _sanitize_name(raw: String, fallback: String) -> String:
	var s := raw.strip_edges()
	if s.is_empty():
		return fallback
	return s.substr(0, 20)


static func _sanitize_civ(civ: String) -> String:
	var c := civ.strip_edges().to_lower()
	return c if DEFAULT_CIVS.has(c) else "oda"


static func _normalize_difficulty_key(v: Variant) -> String:
	if v is int or v is float:
		var idx := clampi(int(v), 0, 2)
		return VALID_DIFFICULTIES[idx]
	var s := str(v).strip_edges().to_lower()
	return s if VALID_DIFFICULTIES.has(s) else "normal"


static func _to_int32_arr(v: Variant) -> PackedInt32Array:
	if v is PackedInt32Array:
		return v
	var out := PackedInt32Array()
	if v is Array:
		out.resize(v.size())
		for i in range(v.size()):
			out[i] = int(v[i])
	return out


static func _to_float32_arr(v: Variant) -> PackedFloat32Array:
	if v is PackedFloat32Array:
		return v
	var out := PackedFloat32Array()
	if v is Array:
		out.resize(v.size())
		for i in range(v.size()):
			out[i] = float(v[i])
	return out


static func _to_string_arr(v: Variant) -> PackedStringArray:
	if v is PackedStringArray:
		return v
	var out := PackedStringArray()
	if v is Array:
		out.resize(v.size())
		for i in range(v.size()):
			out[i] = str(v[i])
	return out


static func _to_json_safe(v: Variant) -> Variant:
	if v is PackedInt32Array:
		var a := []
		for x in (v as PackedInt32Array):
			a.append(int(x))
		return a
	if v is PackedFloat32Array:
		var a := []
		for x in (v as PackedFloat32Array):
			a.append(float(x))
		return a
	if v is PackedStringArray:
		var a := []
		for x in (v as PackedStringArray):
			a.append(str(x))
		return a
	if v is Vector3:
		var vec: Vector3 = v
		return [vec.x, vec.y, vec.z]
	if v is Array:
		var a := []
		for item in (v as Array):
			a.append(_to_json_safe(item))
		return a
	if v is Dictionary:
		var d := {}
		for k in (v as Dictionary).keys():
			d[str(k)] = _to_json_safe((v as Dictionary)[k])
		return d
	return v


static func _decode_fog_rle_gd(rle: PackedByteArray) -> PackedByteArray:
	if rle.size() < 4:
		return PackedByteArray()
	var total := rle.decode_u32(0)
	if total <= 0 or total > 1000000:
		return PackedByteArray()
	var dst := PackedByteArray()
	dst.resize(total)
	var out_idx := 0
	var i := 4
	var n := rle.size()
	while i + 1 < n and out_idx < total:
		var count := int(rle[i])
		var val := int(rle[i + 1])
		var end_idx := mini(total, out_idx + count)
		while out_idx < end_idx:
			dst[out_idx] = val
			out_idx += 1
		i += 2
	return dst


static func _format_clock() -> String:
	var dt := Time.get_time_dict_from_system()
	return "%02d:%02d:%02d" % [int(dt.get("hour", 0)), int(dt.get("minute", 0)), int(dt.get("second", 0))]
