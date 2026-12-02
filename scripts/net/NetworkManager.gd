extends Node
class_name SengokuNetworkManager

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Production ENet UDP Multiplayer Engine
# Architecture:
#   - Host-Authoritative C# RtsSimulation on Peer 1; Clients run deterministic
#     MapGenerator terrain locally (~20ms from 200-byte match_init packet).
#   - ENetMultiplayerPeer (UDP 28960) with COMPRESS_RANGE_CODER enabled on both ends.
#   - UDP LAN / Radmin VPN / Tailscale Auto-Discovery beacon on UDP 28961.
#   - Async background-Thread UPNP port forwarding (never stalls UI).
#   - 15 Hz FastLZ + int16-centimeter Delta Snapshots (unreliable_ordered, ch 1)
#     with periodic 30-tick Full Keyframes + on-demand Keyframe Recovery.
#   - Reliable Events, Chat, Per-Team RLE+FastLZ Fog-of-War & Anti-Cheat Validated
#     Client Commands (reliable, ch 0).
#   - Live 1 Hz UDP RTT Ping, Jitter, TX/RX KB/s & Connection Quality Telemetry.
# =============================================================================

const GAME_PORT := 28960
const DISCOVERY_PORT := 28961
const DISCOVERY_MAGIC := "KNK4K_LAN_V1"
const PROTOCOL_VERSION := "4K-S3"
const MAX_SLOTS := 5
const MAX_REMOTE_CLIENTS := 4
const SNAPSHOT_HZ := 15.0
const SNAPSHOT_INTERVAL := 1.0 / SNAPSHOT_HZ
const KEYFRAME_INTERVAL := 30
const BEACON_INTERVAL := 1.0
const ROOM_EXPIRE_SEC := 4.5
const PING_INTERVAL := 1.0

const DEFAULT_CIVS := ["oda", "takeda", "tokugawa", "iga", "uesugi"]
const VALID_DIFFICULTIES := ["easy", "normal", "hard"]

const UNIT_STRIDE := 44
const BLDG_STRIDE := 22
const RES_STRIDE := 18
const ANIMAL_STRIDE := 18
const PROJ_STRIDE := 20

# Signals for Lobby UI, WorldController, RtsHud, and automated soak tests
signal connection_state_changed(state: String, detail: String)
signal lobby_state_changed(lobby: Dictionary)
signal chat_message_received(sender_name: String, sender_team: int, text: String, timestamp: String)
signal discovered_rooms_changed(rooms: Array)
signal upnp_status_changed(status: String, external_ip: String)
signal match_launch_requested(init_dict: Dictionary)
signal remote_snapshot_received(snap: Dictionary)
signal remote_events_received(events: Array)
signal remote_fog_received(fog_version: int, fog_bytes: PackedByteArray)
signal telemetry_updated(stats: Dictionary)
signal command_routed(team: int, cmd_name: String)
signal returned_to_lobby(reason: String)

# Network peer & role state
var _peer: ENetMultiplayerPeer = null
var _signals_bound: bool = false
var _role: String = "offline" # "offline" | "host" | "client"
var _conn_state: String = "offline" # "offline" | "hosting" | "connecting" | "connected" | "in_game"
var _bound_port: int = GAME_PORT
var _connected_host_ip: String = ""

# Local identity
var local_player_name: String = "Сёгун"
var local_preferred_civ: String = "oda"
var local_team: int = 0

# Lobby state (authoritative on Host, mirrored on Clients)
var room_name: String = "Долина Синсю · Бой"
var difficulty: String = "normal"
var reveal_map: bool = false
var ai_bots_enabled: bool = true
var map_player_count: int = 2
var match_seed: int = 1337
var in_game: bool = false
var slots: Array = [] # Array of 5 slot Dictionaries
var chat_history: Array = [] # Array of chat Dictionaries
var _pending_match_init: Dictionary = {}

# UDP LAN / Radmin VPN Auto-Discovery
var _beacon_tx: PacketPeerUDP = null # Ephemeral unbound UDP sender (zero port conflict!)
var _beacon_accum: float = 0.0
var _discovery_rx: PacketPeerUDP = null
var _discovery_active: bool = false
var _discovered_rooms: Dictionary = {} # key "ip:port" -> Dictionary
var _discovery_prune_accum: float = 0.0

# Async UPnP Thread
var _upnp_thread: Thread = null
var _upnp_mapped_port: int = -1
var _upnp_external_ip: String = ""
var _upnp_status: String = ""
var _upnp_busy: bool = false

# Host simulation binding & delta snapshot state
var _sim_bridge: Node = null
var _snap_accum: float = 0.0
var _snap_seq: int = 0
var _force_next_keyframe: bool = true
var _last_sent_fog_version: int = -1
var _last_sent_winner: int = -1
var _prev_units: Dictionary = {}
var _prev_bldgs: Dictionary = {}
var _prev_res: Dictionary = {}
var _prev_animals: Dictionary = {}
var host_commands_received: int = 0
var snapshots_sent: int = 0

# Client snapshot reconstruction & buffers
var _client_has_keyframe: bool = false
var _client_last_seq: int = -1
var _client_units: Dictionary = {}
var _client_bldgs: Dictionary = {}
var _client_res: Dictionary = {}
var _client_animals: Dictionary = {}
var _client_keyframe_wait_sec: float = 0.0
var latest_remote_snapshot: Dictionary = {}
var latest_remote_fog: PackedByteArray = PackedByteArray()
var latest_remote_fog_version: int = -1
var _pending_remote_events: Array = []
var snapshots_received: int = 0
var keyframes_received: int = 0
var deltas_received: int = 0
var fog_updates_received: int = 0

# Live RTT Ping, Jitter & Bandwidth Telemetry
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
var rtt_ms: float = 0.0
var jitter_ms: float = 0.0
var _rtt_samples: Array[float] = []
var _prev_rtt_ms: float = -1.0
var peer_pings: Dictionary = {} # peer_id -> float ms


func _ready() -> void:
	_reset_slots()
	_bind_multiplayer_signals()


func _exit_tree() -> void:
	leave_room()
	stop_discovery()
	_cleanup_upnp_thread()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)

	# 1. Host UDP LAN / Radmin VPN Discovery Beacon (1.0s)
	if _role == "host" and _peer != null:
		_beacon_accum += dt
		if _beacon_accum >= BEACON_INTERVAL:
			_beacon_accum = 0.0
			_send_discovery_beacon()

	# 2. Client UDP Discovery Listener
	if _discovery_active and _discovery_rx != null:
		_poll_discovery_packets()
		_discovery_prune_accum += dt
		if _discovery_prune_accum >= 0.5:
			_discovery_prune_accum = 0.0
			_prune_stale_rooms()

	# 3. Live RTT Ping & Bandwidth Telemetry
	if _peer != null and (_conn_state == "connected" or _conn_state == "hosting" or _conn_state == "in_game"):
		_ping_accum += dt
		if _ping_accum >= PING_INTERVAL:
			_ping_accum = 0.0
			_send_ping_probes()

		_bw_accum += dt
		if _bw_accum >= 1.0:
			tx_kbps = (float(_bytes_tx_window) / 1024.0) / _bw_accum
			rx_kbps = (float(_bytes_rx_window) / 1024.0) / _bw_accum
			_bytes_tx_window = 0
			_bytes_rx_window = 0
			_bw_accum = 0.0
			telemetry_updated.emit(get_network_telemetry())

		# Client keyframe recovery request if first keyframe was dropped over noisy UDP
		if _role == "client" and in_game and not _client_has_keyframe:
			_client_keyframe_wait_sec += dt
			if _client_keyframe_wait_sec >= 0.5:
				_client_keyframe_wait_sec = 0.0
				_rpc_request_keyframe.rpc_id(1)


# =============================================================================
# 1. NETWORK INTERFACE DETECTION (RADMIN VPN > TAILSCALE > LAN)
# =============================================================================

func detect_best_addresses() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var seen: Dictionary = {}
	var raw_addrs: PackedStringArray = IP.get_local_addresses()

	for addr_raw in raw_addrs:
		var addr: String = addr_raw.strip_edges()
		if addr.is_empty() or addr.contains(":") or seen.has(addr):
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254.") or addr == "0.0.0.0":
			continue
		var parts := addr.split(".")
		if parts.size() != 4:
			continue
		var a := int(parts[0])
		var b := int(parts[1])
		var c := int(parts[2])
		var d := int(parts[3])
		if a < 0 or a > 255 or b < 0 or b > 255 or c < 0 or c > 255 or d < 0 or d > 255:
			continue
		seen[addr] = true

		var priority := 7
		var kind := "wan"
		var badge := "Внешний IP"
		var bcast := ""
		var tip := "Прямое подключение по IP"

		if a == 26:
			priority = 1
			kind = "radmin"
			badge = "Radmin VPN"
			bcast = "26.255.255.255"
			tip = "Radmin VPN активен · комнаты видны автоматически"
		elif a == 100 and b >= 64 and b <= 127:
			priority = 2
			kind = "tailscale"
			badge = "Tailscale (WireGuard)"
			bcast = "100.127.255.255"
			tip = "Tailscale P2P · минимальный пинг"
		elif a == 192 and b == 168:
			# Deprioritize VirtualBox Host-Only (192.168.56.x) below real Wi-Fi/Ethernet LAN
			priority = 6 if c == 56 else 3
			kind = "lan"
			badge = "Локальная сеть (LAN)"
			bcast = "%d.%d.%d.255" % [a, b, c]
			tip = "Домашняя сеть Wi-Fi / Ethernet"
		elif a == 10:
			priority = 4
			kind = "lan"
			badge = "Локальная сеть (LAN)"
			bcast = "%d.%d.%d.255" % [a, b, c]
			tip = "Корпоративная / локальная сеть"
		elif a == 172 and b >= 16 and b <= 31:
			priority = 5
			kind = "lan"
			badge = "Локальная сеть (LAN)"
			bcast = "%d.%d.%d.255" % [a, b, c]
			tip = "Виртуальная / локальная подсеть"

		found.append({
			"ip": addr,
			"priority": priority,
			"kind": kind,
			"badge": badge,
			"broadcast": bcast,
			"tip": tip,
		})

	found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var px := int(x["priority"])
		var py := int(y["priority"])
		if px != py:
			return px < py
		return str(x["ip"]) < str(y["ip"])
	)
	return found


func get_primary_share_ip() -> String:
	var addrs := detect_best_addresses()
	if not addrs.is_empty():
		return str(addrs[0]["ip"])
	return "127.0.0.1"


func get_primary_address_info() -> Dictionary:
	var addrs := detect_best_addresses()
	if not addrs.is_empty():
		return addrs[0]
	return {
		"ip": "127.0.0.1",
		"priority": 99,
		"kind": "loopback",
		"badge": "Локальный ПК",
		"broadcast": "127.0.0.1",
		"tip": "Установите Radmin VPN или Tailscale для игры с друзьями",
	}


func get_broadcast_targets() -> PackedStringArray:
	var targets := PackedStringArray(["255.255.255.255"])
	var seen: Dictionary = {"255.255.255.255": true}
	for entry in detect_best_addresses():
		var bc := str(entry.get("broadcast", ""))
		if not bc.is_empty() and not seen.has(bc):
			seen[bc] = true
			targets.append(bc)
	# Include loopback so same-PC 2-process discovery & QA soak tests work cleanly
	if not seen.has("127.0.0.1"):
		targets.append("127.0.0.1")
	return targets


# =============================================================================
# 2. HOST / JOIN / DISCONNECT & ASYNC UPNP
# =============================================================================

func host_room(
	p_room_name: String = "Долина Синсю · Бой",
	p_host_name: String = "Сёгун",
	port: int = GAME_PORT,
	p_civ: String = "oda",
	enable_upnp: bool = false
) -> Error:
	leave_room()
	_bind_multiplayer_signals()

	_peer = ENetMultiplayerPeer.new()
	_peer.set_bind_ip("*")
	var err := _peer.create_server(port, MAX_REMOTE_CLIENTS, 2)
	if err != OK:
		_peer = null
		_set_conn_state("offline", "Не удалось открыть UDP порт %d (код %d)" % [port, err])
		return err

	if _peer.host != null:
		_peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)

	multiplayer.multiplayer_peer = _peer
	_role = "host"
	_bound_port = port
	_connected_host_ip = get_primary_share_ip()
	room_name = p_room_name.strip_edges() if not p_room_name.strip_edges().is_empty() else "Долина Синсю · Бой"
	local_player_name = p_host_name.strip_edges() if not p_host_name.strip_edges().is_empty() else "Сёгун"
	local_preferred_civ = _sanitize_civ(p_civ)
	local_team = 0
	in_game = false
	match_seed = int(Time.get_unix_time_from_system()) % 899999 + 100000
	chat_history.clear()
	_reset_net_counters()
	_reset_slots()

	# Place Host in Slot 0
	slots[0]["peer_id"] = 1
	slots[0]["name"] = local_player_name
	slots[0]["civ"] = local_preferred_civ
	slots[0]["ready"] = true
	slots[0]["is_ai"] = false
	slots[0]["enabled"] = true
	slots[0]["ping_ms"] = 0
	_recompute_slot_ai_flags()

	# Prepare unbound ephemeral UDP socket for LAN / Radmin VPN beacons
	_beacon_tx = PacketPeerUDP.new()
	_beacon_tx.set_broadcast_enabled(true)
	_beacon_accum = 0.0

	_set_conn_state("hosting", "Комната открыта на %s:%d" % [_connected_host_ip, port])
	_send_discovery_beacon()
	_emit_lobby_state()

	if enable_upnp:
		try_upnp_forward(port)

	return OK


func join_room(
	ip: String,
	port: int = GAME_PORT,
	p_player_name: String = "Даймё",
	p_civ: String = "takeda"
) -> Error:
	leave_room()
	_bind_multiplayer_signals()

	var clean_ip := ip.strip_edges()
	var clean_port := port
	if clean_ip.contains(":"):
		var parts := clean_ip.split(":")
		clean_ip = parts[0].strip_edges()
		if parts.size() >= 2 and int(parts[1]) > 0:
			clean_port = clampi(int(parts[1]), 1, 65535)
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(clean_ip, clean_port, 2)
	if err != OK:
		_peer = null
		_set_conn_state("offline", "Ошибка подключения к %s:%d (код %d)" % [clean_ip, clean_port, err])
		return err

	if _peer.host != null:
		_peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)

	multiplayer.multiplayer_peer = _peer
	_role = "client"
	_bound_port = clean_port
	_connected_host_ip = clean_ip
	local_player_name = p_player_name.strip_edges() if not p_player_name.strip_edges().is_empty() else "Даймё"
	local_preferred_civ = _sanitize_civ(p_civ)
	local_team = -1
	in_game = false
	chat_history.clear()
	_reset_net_counters()
	_reset_slots()

	_set_conn_state("connecting", "Подключение к %s:%d..." % [clean_ip, clean_port])
	return OK


func leave_room() -> void:
	if _beacon_tx != null:
		_beacon_tx.close()
		_beacon_tx = null

	if _upnp_mapped_port > 0 and not _upnp_busy:
		_remove_upnp_mapping_async(_upnp_mapped_port)

	if _peer != null:
		_peer.close()
		_peer = null

	if multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null

	var was_active := _role != "offline"
	_role = "offline"
	in_game = false
	local_team = 0
	_connected_host_ip = ""
	_sim_bridge = null
	_pending_match_init = {}
	_reset_net_counters()
	_reset_slots()

	if was_active:
		_set_conn_state("offline", "Отключено от сетевой комнаты")
		_emit_lobby_state()


func try_upnp_forward(port: int = GAME_PORT) -> void:
	if _upnp_busy:
		return
	_cleanup_upnp_thread()
	_upnp_busy = true
	_upnp_status = "Поиск UPnP-роутера..."
	upnp_status_changed.emit(_upnp_status, _upnp_external_ip)
	_upnp_thread = Thread.new()
	var err := _upnp_thread.start(_upnp_worker_add.bind(port))
	if err != OK:
		_upnp_busy = false
		_upnp_status = "UPnP поток недоступен"
		upnp_status_changed.emit(_upnp_status, "")


func _upnp_worker_add(port: int) -> void:
	var upnp := UPNP.new()
	var disc_err := upnp.discover(2000, 2, "InternetGatewayDevice")
	if disc_err != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_on_upnp_done", false, "UPnP роутер не найден (используйте Radmin VPN / Tailscale)", "", -1)
		return
	var gw := upnp.get_gateway()
	if gw == null or not gw.is_valid_gateway():
		call_deferred("_on_upnp_done", false, "Шлюз UPnP недоступен", "", -1)
		return
	var map_err := upnp.add_port_mapping(port, port, "KamiNoKuni4K", "UDP", 3600)
	if map_err != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_on_upnp_done", false, "UPnP отклонён роутером (код %d)" % map_err, "", -1)
		return
	var ext_ip := upnp.query_external_address()
	call_deferred("_on_upnp_done", true, "UPnP порт UDP %d открыт (%s)" % [port, ext_ip], ext_ip, port)


func _on_upnp_done(ok: bool, msg: String, ext_ip: String, mapped_port: int) -> void:
	_upnp_busy = false
	_upnp_status = msg
	if ok:
		_upnp_external_ip = ext_ip
		_upnp_mapped_port = mapped_port
	if _upnp_thread != null and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	upnp_status_changed.emit(_upnp_status, _upnp_external_ip)


func _remove_upnp_mapping_async(port: int) -> void:
	_upnp_mapped_port = -1
	_upnp_external_ip = ""
	if _upnp_busy:
		return
	_cleanup_upnp_thread()
	_upnp_thread = Thread.new()
	_upnp_thread.start(func() -> void:
		var upnp := UPNP.new()
		if upnp.discover(1200, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS:
			upnp.delete_port_mapping(port, "UDP")
	)


func _cleanup_upnp_thread() -> void:
	if _upnp_thread != null:
		if _upnp_thread.is_started():
			_upnp_thread.wait_to_finish()
		_upnp_thread = null


# =============================================================================
# 3. UDP LAN / RADMIN VPN AUTO-DISCOVERY (PORT 28961)
# =============================================================================

func start_discovery() -> Error:
	if _discovery_active and _discovery_rx != null:
		return OK
	_discovery_rx = PacketPeerUDP.new()
	_discovery_rx.set_broadcast_enabled(true)
	var err := _discovery_rx.bind(DISCOVERY_PORT, "*")
	if err != OK:
		# Graceful degradation if another client on the exact same PC already holds UDP 28961
		_discovery_rx.close()
		_discovery_rx = null
		_discovery_active = false
		return err
	_discovery_active = true
	_discovered_rooms.clear()
	discovered_rooms_changed.emit([])
	return OK


func stop_discovery() -> void:
	_discovery_active = false
	if _discovery_rx != null:
		_discovery_rx.close()
		_discovery_rx = null
	_discovered_rooms.clear()


func get_discovered_rooms() -> Array:
	var list: Array = []
	for key in _discovered_rooms.keys():
		list.append(_discovered_rooms[key])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("room_name", "")) < str(b.get("room_name", ""))
	)
	return list


func _send_discovery_beacon() -> void:
	if _beacon_tx == null or _role != "host":
		return
	var human_count := 0
	var max_p := 0
	for s in slots:
		if int(s["peer_id"]) > 0:
			human_count += 1
		if bool(s["enabled"]) or int(s["peer_id"]) > 0:
			max_p += 1
	max_p = maxi(2, max_p)

	var payload := {
		"magic": DISCOVERY_MAGIC,
		"room_name": room_name,
		"host_name": local_player_name,
		"host_ip": get_primary_share_ip(),
		"port": _bound_port,
		"players": human_count,
		"max_players": max_p if ai_bots_enabled else MAX_SLOTS,
		"map_players": map_player_count,
		"in_game": in_game,
		"version": PROTOCOL_VERSION,
	}
	var raw: PackedByteArray = JSON.stringify(payload).to_utf8_buffer()
	for target in get_broadcast_targets():
		if _beacon_tx.set_dest_address(target, DISCOVERY_PORT) == OK:
			_beacon_tx.put_packet(raw)


func _poll_discovery_packets() -> void:
	var changed := false
	var now_sec := Time.get_ticks_msec() * 0.001
	var local_addrs := IP.get_local_addresses()
	while _discovery_rx != null and _discovery_rx.get_available_packet_count() > 0:
		var pkt: PackedByteArray = _discovery_rx.get_packet()
		var sender_ip: String = _discovery_rx.get_packet_ip()
		if pkt.is_empty():
			continue
		var txt := pkt.get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(txt)
		if not (parsed is Dictionary):
			continue
		var d: Dictionary = parsed
		if str(d.get("magic", "")) != DISCOVERY_MAGIC:
			continue
		var advertised_ip := str(d.get("host_ip", ""))
		var connect_ip := sender_ip
		if connect_ip.is_empty() or connect_ip == "0.0.0.0":
			connect_ip = advertised_ip
		# Prefer the Host's advertised primary IP (Radmin VPN) when beacon arrives from the same PC
		if (connect_ip == "127.0.0.1" or local_addrs.has(connect_ip)) and not advertised_ip.is_empty():
			connect_ip = advertised_ip
		var port := int(d.get("port", GAME_PORT))
		var key := "%s:%d" % [connect_ip, port]
		var entry := {
			"key": key,
			"room_name": str(d.get("room_name", "Сэнгоку Бой")),
			"host_name": str(d.get("host_name", "Хост")),
			"host_ip": connect_ip,
			"sender_ip": sender_ip,
			"port": port,
			"players": int(d.get("players", 1)),
			"max_players": int(d.get("max_players", 2)),
			"map_players": int(d.get("map_players", 2)),
			"in_game": bool(d.get("in_game", false)),
			"version": str(d.get("version", PROTOCOL_VERSION)),
			"last_seen": now_sec,
		}
		var prev: Dictionary = _discovered_rooms.get(key, {})
		if prev.is_empty() or prev.get("players") != entry["players"] or prev.get("in_game") != entry["in_game"] or prev.get("room_name") != entry["room_name"]:
			changed = true
		_discovered_rooms[key] = entry

	if changed:
		discovered_rooms_changed.emit(get_discovered_rooms())


func _prune_stale_rooms() -> void:
	if _discovered_rooms.is_empty():
		return
	var now_sec := Time.get_ticks_msec() * 0.001
	var removed := false
	for key in _discovered_rooms.keys():
		var last_seen := float(_discovered_rooms[key].get("last_seen", 0.0))
		if now_sec - last_seen > ROOM_EXPIRE_SEC:
			_discovered_rooms.erase(key)
			removed = true
	if removed:
		discovered_rooms_changed.emit(get_discovered_rooms())


# =============================================================================
# 4. MULTIPLAYER SIGNAL HANDLERS & LOBBY SYNC (RELIABLE CHANNEL 0)
# =============================================================================

func _bind_multiplayer_signals() -> void:
	if _signals_bound or multiplayer == null:
		return
	_signals_bound = true
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func _on_peer_connected(peer_id: int) -> void:
	if _role != "host":
		return
	if in_game:
		# Match already running — reject late joiners cleanly
		if _peer != null:
			_peer.disconnect_peer(peer_id)
		return
	var slot_idx := _find_open_slot_for_human()
	if slot_idx < 0:
		if _peer != null:
			_peer.disconnect_peer(peer_id)
		return
	slots[slot_idx]["peer_id"] = peer_id
	slots[slot_idx]["name"] = "Игрок %d" % (slot_idx + 1)
	slots[slot_idx]["ready"] = false
	slots[slot_idx]["is_ai"] = false
	slots[slot_idx]["enabled"] = true
	slots[slot_idx]["ping_ms"] = 0
	peer_pings[peer_id] = 0.0
	_recompute_slot_ai_flags()
	_broadcast_lobby_state()
	_send_discovery_beacon()


func _on_peer_disconnected(peer_id: int) -> void:
	if _role != "host":
		return
	peer_pings.erase(peer_id)
	var disconnected_name := ""
	for i in range(slots.size()):
		if int(slots[i]["peer_id"]) == peer_id:
			disconnected_name = str(slots[i]["name"])
			slots[i]["peer_id"] = 0
			slots[i]["name"] = ""
			slots[i]["ready"] = false
			slots[i]["ping_ms"] = 0
			break
	_recompute_slot_ai_flags()
	if not disconnected_name.is_empty():
		_broadcast_system_chat("%s покинул комнату." % disconnected_name)
	_broadcast_lobby_state()
	_send_discovery_beacon()


func _on_connected_to_server() -> void:
	_set_conn_state("connected", "Подключено к комнате %s:%d" % [_connected_host_ip, _bound_port])
	_rpc_client_hello.rpc_id(1, local_player_name, local_preferred_civ)


func _on_connection_failed() -> void:
	var target := "%s:%d" % [_connected_host_ip, _bound_port]
	leave_room()
	_set_conn_state("offline", "Не удалось подключиться к %s (проверьте IP и порт)" % target)


func _on_server_disconnected() -> void:
	leave_room()
	_set_conn_state("offline", "Хост закрыл комнату или соединение потеряно")
	returned_to_lobby.emit("Соединение с хостом разорвано")


func _reset_slots() -> void:
	slots.clear()
	for i in range(MAX_SLOTS):
		slots.append({
			"team": i,
			"peer_id": 0,
			"name": "Сёгунат ИИ %d" % (i + 1) if i < map_player_count else "",
			"civ": DEFAULT_CIVS[i],
			"ready": false,
			"is_ai": i < map_player_count and ai_bots_enabled,
			"enabled": i < map_player_count,
			"ping_ms": 0,
		})


func _find_open_slot_for_human() -> int:
	# First try within active map_player_count, then expand up to MAX_SLOTS
	for i in range(MAX_SLOTS):
		if int(slots[i]["peer_id"]) == 0:
			return i
	return -1


func _recompute_slot_ai_flags() -> void:
	var highest_human := 0
	for i in range(MAX_SLOTS):
		if int(slots[i]["peer_id"]) > 0:
			highest_human = maxi(highest_human, i)
	if highest_human + 1 > map_player_count:
		map_player_count = clampi(highest_human + 1, 2, MAX_SLOTS)

	for i in range(MAX_SLOTS):
		var pid := int(slots[i]["peer_id"])
		if pid > 0:
			slots[i]["is_ai"] = false
			slots[i]["enabled"] = true
		else:
			if ai_bots_enabled and i < map_player_count:
				slots[i]["is_ai"] = true
				slots[i]["enabled"] = true
				slots[i]["name"] = "Сёгунат ИИ %d" % (i + 1)
				slots[i]["ready"] = true
			else:
				slots[i]["is_ai"] = false
				slots[i]["enabled"] = false
				slots[i]["name"] = ""
				slots[i]["ready"] = false


func get_lobby_state() -> Dictionary:
	return {
		"role": _role,
		"conn_state": _conn_state,
		"room_name": room_name,
		"host_ip": _connected_host_ip,
		"port": _bound_port,
		"difficulty": difficulty,
		"reveal_map": reveal_map,
		"ai_bots_enabled": ai_bots_enabled,
		"map_player_count": map_player_count,
		"match_seed": match_seed,
		"in_game": in_game,
		"local_team": local_team,
		"slots": slots.duplicate(true),
	}


func _emit_lobby_state() -> void:
	lobby_state_changed.emit(get_lobby_state())


func _broadcast_lobby_state() -> void:
	if _role != "host":
		return
	var state := get_lobby_state()
	if _peer != null and multiplayer != null and multiplayer.get_peers().size() > 0:
		var wire_state := state.duplicate(true)
		wire_state.erase("role")
		wire_state.erase("local_team")
		_rpc_sync_lobby.rpc(wire_state)
	_emit_lobby_state()


func set_local_civ(civ: String) -> void:
	var clean := _sanitize_civ(civ)
	local_preferred_civ = clean
	if _role == "host":
		slots[0]["civ"] = clean
		_broadcast_lobby_state()
	elif _role == "client" and _peer != null:
		_rpc_client_set_civ.rpc_id(1, clean)


func set_slot_civ(slot_idx: int, civ: String) -> void:
	if _role != "host" or slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return
	slots[slot_idx]["civ"] = _sanitize_civ(civ)
	_broadcast_lobby_state()


func set_local_ready(ready: bool) -> void:
	if _role == "host":
		slots[0]["ready"] = ready
		_broadcast_lobby_state()
	elif _role == "client" and _peer != null:
		_rpc_client_set_ready.rpc_id(1, ready)


func set_ai_bots_enabled(enabled: bool) -> void:
	if _role != "host":
		return
	ai_bots_enabled = enabled
	_recompute_slot_ai_flags()
	_broadcast_system_chat("ИИ боты включены." if enabled else "ИИ боты убраны — только живые игроки!")
	_broadcast_lobby_state()
	_send_discovery_beacon()


func set_map_player_count(count: int) -> void:
	if _role != "host":
		return
	map_player_count = clampi(count, 2, MAX_SLOTS)
	_recompute_slot_ai_flags()
	_broadcast_lobby_state()
	_send_discovery_beacon()


func set_difficulty(diff: String) -> void:
	if _role != "host":
		return
	var d := diff.to_lower()
	difficulty = d if VALID_DIFFICULTIES.has(d) else "normal"
	_broadcast_lobby_state()


func set_reveal_map(reveal: bool) -> void:
	if _role != "host":
		return
	reveal_map = reveal
	_broadcast_lobby_state()


func set_match_seed(seed_val: int) -> void:
	if _role != "host":
		return
	match_seed = seed_val
	_broadcast_lobby_state()


func send_chat(text: String) -> void:
	var msg := text.strip_edges()
	if msg.is_empty():
		return
	if msg.length() > 240:
		msg = msg.substr(0, 240)
	if _role == "host":
		var ts := _format_clock()
		_append_and_emit_chat(local_player_name, 0, msg, ts)
		if _peer != null and multiplayer.get_peers().size() > 0:
			_rpc_receive_chat.rpc(local_player_name, 0, msg, ts)
	elif _role == "client" and _peer != null:
		_rpc_send_chat.rpc_id(1, msg)


func _broadcast_system_chat(text: String) -> void:
	var ts := _format_clock()
	_append_and_emit_chat("Система", -1, text, ts)
	if _role == "host" and _peer != null and multiplayer.get_peers().size() > 0:
		_rpc_receive_chat.rpc("Система", -1, text, ts)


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


func can_launch_match() -> bool:
	if _role != "host" or _peer == null or in_game:
		return false
	var active_count := 0
	for s in slots:
		if bool(s["enabled"]):
			active_count += 1
			if int(s["peer_id"]) > 1 and not bool(s["ready"]):
				return false
	return active_count >= 1


func launch_match() -> bool:
	if _role != "host" or _peer == null:
		return false

	var slot_civs := PackedStringArray()
	var player_names := PackedStringArray()
	var human_teams := PackedInt32Array()
	var active_teams := PackedInt32Array()
	var max_active := 1

	for i in range(MAX_SLOTS):
		var s: Dictionary = slots[i]
		slot_civs.append(_sanitize_civ(str(s["civ"])))
		player_names.append(str(s["name"]))
		var pid := int(s["peer_id"])
		if pid > 0:
			human_teams.append(i)
		if bool(s["enabled"]) or pid > 0:
			active_teams.append(i)
			if i > max_active:
				max_active = i

	if active_teams.is_empty():
		active_teams.append(0)
	if human_teams.is_empty():
		human_teams.append(0)

	var effective_map_players := clampi(maxi(active_teams.size(), max_active + 1), 2, MAX_SLOTS)

	in_game = true
	_reset_match_replication_state()
	_set_conn_state("in_game", "Сетевой бой запущен (%d активных кланов)" % active_teams.size())
	_send_discovery_beacon()

	var base_init := {
		"slot_civs": slot_civs,
		"human_teams": human_teams,
		"active_teams": active_teams,
		"player_names": player_names,
		"map_player_count": effective_map_players,
		"difficulty": difficulty,
		"seed": match_seed,
		"reveal_map": reveal_map,
		"ai_bots_enabled": ai_bots_enabled,
		"room_name": room_name,
		"your_team": 0,
		"is_host": true,
	}
	_pending_match_init = base_init

	# Send personalized reliable match_init to every connected client
	for i in range(MAX_SLOTS):
		var pid := int(slots[i]["peer_id"])
		if pid > 1:
			var client_init := base_init.duplicate(true)
			client_init["your_team"] = i
			client_init["is_host"] = false
			_rpc_match_init.rpc_id(pid, client_init)

	match_launch_requested.emit(base_init)
	return true


func return_all_to_lobby(reason: String = "") -> void:
	in_game = false
	_sim_bridge = null
	_reset_match_replication_state()
	if _role == "host":
		_set_conn_state("hosting", "Возврат в лобби")
		if _peer != null and multiplayer.get_peers().size() > 0:
			_rpc_return_to_lobby.rpc(reason)
		_broadcast_lobby_state()
		_send_discovery_beacon()
	returned_to_lobby.emit(reason)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_client_hello(p_name: String, preferred_civ: String) -> void:
	if _role != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var idx := get_peer_team(sender_id)
	if idx < 0:
		return
	var clean_name := p_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Игрок %d" % (idx + 1)
	if clean_name.length() > 24:
		clean_name = clean_name.substr(0, 24)
	slots[idx]["name"] = clean_name
	slots[idx]["civ"] = _sanitize_civ(preferred_civ)
	slots[idx]["ready"] = false
	_broadcast_system_chat("%s вошёл в комнату (слот %d)." % [clean_name, idx + 1])
	_broadcast_lobby_state()


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_client_set_civ(civ: String) -> void:
	if _role != "host" or in_game:
		return
	var idx := get_peer_team(multiplayer.get_remote_sender_id())
	if idx < 0:
		return
	slots[idx]["civ"] = _sanitize_civ(civ)
	_broadcast_lobby_state()


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_client_set_ready(ready: bool) -> void:
	if _role != "host" or in_game:
		return
	var idx := get_peer_team(multiplayer.get_remote_sender_id())
	if idx < 0:
		return
	slots[idx]["ready"] = ready
	_broadcast_lobby_state()


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_send_chat(text: String) -> void:
	if _role != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var idx := get_peer_team(sender_id)
	if idx < 0:
		return
	var msg := text.strip_edges()
	if msg.is_empty():
		return
	if msg.length() > 240:
		msg = msg.substr(0, 240)
	var sender_name := str(slots[idx]["name"])
	var ts := _format_clock()
	_append_and_emit_chat(sender_name, idx, msg, ts)
	_rpc_receive_chat.rpc(sender_name, idx, msg, ts)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_sync_lobby(state: Dictionary) -> void:
	if _role != "client":
		return
	room_name = str(state.get("room_name", room_name))
	difficulty = str(state.get("difficulty", difficulty))
	reveal_map = bool(state.get("reveal_map", reveal_map))
	ai_bots_enabled = bool(state.get("ai_bots_enabled", ai_bots_enabled))
	map_player_count = int(state.get("map_player_count", map_player_count))
	match_seed = int(state.get("match_seed", match_seed))
	if not in_game:
		in_game = bool(state.get("in_game", in_game))
	var incoming_slots: Array = state.get("slots", [])
	if incoming_slots.size() == MAX_SLOTS:
		slots = incoming_slots.duplicate(true)
	var my_id := multiplayer.get_unique_id()
	local_team = get_peer_team(my_id)
	_emit_lobby_state()


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_receive_chat(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	_append_and_emit_chat(sender_name, sender_team, text, ts)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_match_init(init_dict: Dictionary) -> void:
	if _role != "client":
		return
	in_game = true
	local_team = int(init_dict.get("your_team", 1))
	_pending_match_init = init_dict.duplicate(true)
	_reset_match_replication_state()
	_set_conn_state("in_game", "Загрузка карты (Клан %d)..." % (local_team + 1))
	match_launch_requested.emit(_pending_match_init)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_return_to_lobby(reason: String) -> void:
	in_game = false
	_sim_bridge = null
	_reset_match_replication_state()
	_set_conn_state("connected", "Возврат в лобби")
	returned_to_lobby.emit(reason)


# =============================================================================
# 5. HOST-AUTHORITATIVE IN-GAME DELTA SNAPSHOTS (FASTLZ + INT16 QUANTIZATION)
# =============================================================================

func bind_sim_bridge(bridge: Node) -> void:
	_sim_bridge = bridge


func host_broadcast_snapshot(
	snap: Dictionary,
	events: Array = [],
	sim_bridge: Node = null,
	force_send: bool = false
) -> void:
	if _role != "host" or _peer == null or not in_game or snap.is_empty():
		return
	if sim_bridge != null:
		_sim_bridge = sim_bridge
	var remote_peers := multiplayer.get_peers()
	if remote_peers.is_empty():
		return

	# 1. Reliable events on Channel 0 (NEVER drop combat hits / VFX / audio / victory cues!)
	if not events.is_empty():
		var comp_ev := _compress_var(events)
		_record_tx(comp_ev.size() * remote_peers.size(), false)
		_rpc_sim_events.rpc(comp_ev)

	# 2. Reliable per-client Fog-of-War on Channel 0 ONLY when fog_version changes!
	var fog_ver := int(snap.get("fog_version", -1))
	if _sim_bridge != null and fog_ver != _last_sent_fog_version and _sim_bridge.has_method("GetTeamFogRle"):
		_last_sent_fog_version = fog_ver
		for peer_id in remote_peers:
			var pteam := get_peer_team(peer_id)
			if pteam >= 0:
				var rle: PackedByteArray = _sim_bridge.GetTeamFogRle(pteam)
				if not rle.is_empty():
					var comp_fog := _compress_bytes(rle)
					_record_tx(comp_fog.size(), false)
					_rpc_fog_update.rpc_id(peer_id, fog_ver, comp_fog)

	# 3. Pace state snapshots to 15 Hz (immediately flush on keyframe / winner change / force)
	var now_sec := Time.get_ticks_usec() * 0.000001
	var winner := int(snap.get("winner", -1))
	var winner_changed := winner != _last_sent_winner and winner >= 0
	if not force_send and not _force_next_keyframe and not winner_changed:
		if (now_sec - _snap_accum) < SNAPSHOT_INTERVAL:
			return
	_snap_accum = now_sec

	var is_keyframe := _force_next_keyframe or (_snap_seq == 0) or ((_snap_seq % KEYFRAME_INTERVAL) == 0) or winner_changed
	_force_next_keyframe = false
	_snap_seq += 1

	var comp_snap := _encode_delta_snapshot(snap, is_keyframe)
	snapshots_sent += 1
	_record_tx(comp_snap.size() * remote_peers.size(), true)

	if winner_changed:
		_last_sent_winner = winner
	# Send full keyframes, game-over transitions, and >MTU payloads reliably on ch 0 (zero ENet MTU warnings);
	# compact 15 Hz deltas (<1300B) fly on unreliable_ordered ch 1 for minimum latency.
	if is_keyframe or winner_changed or comp_snap.size() > 1300:
		_rpc_snapshot_reliable.rpc(comp_snap)
	else:
		_rpc_snapshot_delta.rpc(comp_snap)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_keyframe() -> void:
	if _role == "host":
		_force_next_keyframe = true


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _rpc_snapshot_delta(packed: PackedByteArray) -> void:
	_handle_incoming_snapshot(packed)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_snapshot_reliable(packed: PackedByteArray) -> void:
	_handle_incoming_snapshot(packed)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_sim_events(packed: PackedByteArray) -> void:
	_record_rx(packed.size(), false)
	var dec: Variant = _decompress_var(packed)
	if dec is Array and not dec.is_empty():
		_pending_remote_events.append_array(dec)
		remote_events_received.emit(dec)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_fog_update(fog_ver: int, packed: PackedByteArray) -> void:
	_record_rx(packed.size(), false)
	var rle := _decompress_bytes(packed)
	if rle.is_empty():
		return
	var decoded := _decode_fog_rle_gd(rle)
	if decoded.is_empty():
		return
	latest_remote_fog = decoded
	latest_remote_fog_version = fog_ver
	fog_updates_received += 1
	if _sim_bridge != null and _sim_bridge.has_method("ApplyClientFogRle"):
		_sim_bridge.ApplyClientFogRle(rle)
	remote_fog_received.emit(fog_ver, decoded)


func pop_remote_events() -> Array:
	if _pending_remote_events.is_empty():
		return []
	var copy := _pending_remote_events.duplicate()
	_pending_remote_events.clear()
	return copy


func _encode_delta_snapshot(snap: Dictionary, is_keyframe: bool) -> PackedByteArray:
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

	var u_len := u_ids.size()
	var u_seen: Dictionary = {}
	var u_changed_indices: PackedInt32Array = PackedInt32Array()

	for i in range(u_len):
		var id := u_ids[i]
		var p := u_pos[i]
		var x_cm := clampi(int(round(p.x * 100.0)), -32767, 32767)
		var y_cm := clampi(int(round(p.y * 100.0)), -32767, 32767)
		var z_cm := clampi(int(round(p.z * 100.0)), -32767, 32767)
		var rot_i := clampi(int(round(wrapf(u_rot[i], -PI, PI) * 10000.0)), -32767, 32767)
		var hp_i := clampi(int(round(u_hp[i] * 2.0)), 0, 65535)
		var mhp_i := clampi(int(round(u_mhp[i] * 2.0)), 0, 65535)
		var anim_i := u_anims[i]
		var fl_i := u_flags[i]
		var ord_i := u_ord[i]
		var mana_i := clampi(int(round(u_mana[i] * 4.0)), 0, 65535)
		var sig: Array = [x_cm, y_cm, z_cm, rot_i, hp_i, mhp_i, anim_i, fl_i, ord_i, u_stance[i], u_form[i], u_hlvl[i], mana_i, u_pid[i], u_pby[i], u_teams[i]]
		u_seen[id] = sig
		if is_keyframe or not _prev_units.has(id) or _prev_units[id] != sig:
			u_changed_indices.append(i)

	var u_rm := PackedInt32Array()
	if not is_keyframe:
		for old_id in _prev_units.keys():
			if not u_seen.has(old_id):
				u_rm.append(int(old_id))
	_prev_units = u_seen

	var u_bin := PackedByteArray()
	u_bin.resize(u_changed_indices.size() * UNIT_STRIDE)
	for out_i in range(u_changed_indices.size()):
		var i := u_changed_indices[out_i]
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

	# --- BUILDINGS DELTA ---
	var b_ids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
	var b_kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var b_pos: PackedVector3Array = snap.get("bldg_positions", PackedVector3Array())
	var b_rot: PackedFloat32Array = snap.get("bldg_rotations", PackedFloat32Array())
	var b_hp: PackedFloat32Array = snap.get("bldg_hp", PackedFloat32Array())
	var b_mhp: PackedFloat32Array = snap.get("bldg_max_hp", PackedFloat32Array())
	var b_prog: PackedFloat32Array = snap.get("bldg_progress", PackedFloat32Array())
	var b_flags: PackedInt32Array = snap.get("bldg_flags", PackedInt32Array())

	var b_seen: Dictionary = {}
	var b_changed := PackedInt32Array()
	for i in range(b_ids.size()):
		var id := b_ids[i]
		var hp_i := clampi(int(round(b_hp[i] * 2.0)), 0, 65535)
		var mhp_i := clampi(int(round(b_mhp[i] * 2.0)), 0, 65535)
		var prog_i := clampi(int(round(clampf(b_prog[i], 0.0, 1.0) * 10000.0)), 0, 65535)
		var sig: Array = [hp_i, mhp_i, prog_i, b_flags[i], b_teams[i]]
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

	# --- RESOURCES DELTA (skips 99% of unchanged trees/mines on delta ticks!) ---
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

	# --- PROJECTILES (transient, compact binary) ---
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
		"wn": int(snap.get("winner", -1)),
		"pc": int(snap.get("player_count", 2)),
		"fv": int(snap.get("fog_version", 0)),
		"sp": snappedf(float(snap.get("sunmo_peace_timer", 0.0)), 0.05),
		"sm": snappedf(float(snap.get("sim_ms", 0.0)), 0.01),
		"dt": str(snap.get("dialog_title", "")),
		"dx": str(snap.get("dialog_text", "")),
		"u": u_bin,
		"ur": u_rm,
		"b": b_bin,
		"br": b_rm,
		"r": r_bin,
		"rr": r_rm,
		"a": a_bin,
		"ar": a_rm,
		"pr": p_bin,
		"pl": snap.get("players", []),
		"lf": snap.get("lava_fissures", []),
		"ss": snap.get("solar_suns", []),
		"tr": snap.get("treasures", []),
	}
	return _compress_var(pkt)


func _handle_incoming_snapshot(packed: PackedByteArray) -> void:
	if _role != "client":
		return
	_record_rx(packed.size(), true)
	var dec: Variant = _decompress_var(packed)
	if not (dec is Dictionary):
		return
	var pkt: Dictionary = dec
	var seq := int(pkt.get("seq", -1))
	if seq <= _client_last_seq:
		return
	var is_kf := bool(pkt.get("kf", false))
	if not is_kf and not _client_has_keyframe:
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

	# Apply unit removals & updates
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

	# Apply building removals & updates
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
		]

	# Apply resource removals & updates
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

	# Apply animal removals & updates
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

	# Materialize exact SimBridge.PollSnapshot() dictionary schema for WorldController & RtsHud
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
	idx = 0
	for rec in _client_bldgs.values():
		b_ids[idx] = rec[0]
		b_kinds[idx] = rec[1]
		b_teams[idx] = rec[2]
		b_pos[idx] = rec[3]
		b_rot[idx] = rec[4]
		b_hp[idx] = rec[5]
		b_mhp[idx] = rec[6]
		b_prog[idx] = rec[7]
		b_flags[idx] = rec[8]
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

	return {
		"tick": int(pkt.get("tk", 0)),
		"elapsed": float(pkt.get("el", 0.0)),
		"paused": bool(pkt.get("pa", false)),
		"game_speed": float(pkt.get("gs", 1.0)),
		"ai_enabled": bool(pkt.get("ai", false)),
		"winner": int(pkt.get("wn", -1)),
		"player_count": int(pkt.get("pc", 2)),
		"fog_version": int(pkt.get("fv", 0)),
		"sunmo_peace_timer": float(pkt.get("sp", 0.0)),
		"sim_ms": float(pkt.get("sm", 0.0)),
		"dialog_title": str(pkt.get("dt", "")),
		"dialog_text": str(pkt.get("dx", "")),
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
		"players": pkt.get("pl", []),
		"lava_fissures": pkt.get("lf", []),
		"solar_suns": pkt.get("ss", []),
		"treasures": pkt.get("tr", []),
	}


# =============================================================================
# 6. RELIABLE CLIENT -> HOST COMMAND ROUTING (STRICT TEAM VALIDATION)
# =============================================================================

func send_cmd(cmd_name: String, args: Array = []) -> void:
	if _role == "host":
		_dispatch_team_cmd(local_team, cmd_name, args)
	elif _role == "client" and _peer != null and in_game:
		var est_bytes := var_to_bytes(args).size() + cmd_name.length() + 12
		_record_tx(est_bytes, false)
		_rpc_client_cmd.rpc_id(1, cmd_name, args)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_client_cmd(cmd_name: String, args: Array) -> void:
	if _role != "host" or not in_game or _sim_bridge == null:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var sender_team := get_peer_team(sender_id)
	if sender_team < 0:
		return
	_record_rx(var_to_bytes(args).size() + cmd_name.length() + 12, false)
	_dispatch_team_cmd(sender_team, cmd_name, args)


func _dispatch_team_cmd(team: int, cmd_name: String, args: Array) -> void:
	if _sim_bridge == null or team < 0 or team >= MAX_SLOTS:
		return
	var key := cmd_name.to_lower()
	match key:
		"move":
			if args.size() >= 3:
				_sim_bridge.CmdMoveForTeam(team, _to_int32_arr(args[0]), float(args[1]), float(args[2]), bool(args[3]) if args.size() >= 4 else false)
		"attack_unit":
			if args.size() >= 2:
				_sim_bridge.CmdAttackUnitForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"attack_building":
			if args.size() >= 2:
				_sim_bridge.CmdAttackBuildingForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"hunt_animal":
			if args.size() >= 2:
				_sim_bridge.CmdHuntAnimalForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"gather":
			if args.size() >= 2:
				_sim_bridge.CmdGatherForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"gather_farm":
			if args.size() >= 2:
				_sim_bridge.CmdGatherFarmForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"build":
			if args.size() >= 4:
				_sim_bridge.CmdBuildForTeam(team, _to_int32_arr(args[0]), str(args[1]), float(args[2]), float(args[3]), float(args[4]) if args.size() >= 5 else 0.0)
		"repair":
			if args.size() >= 2:
				_sim_bridge.CmdRepairForTeam(team, _to_int32_arr(args[0]), int(args[1]))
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
				_sim_bridge.CmdCastBrushForTeam(team, str(args[0]), float(args[1]), float(args[2]))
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
		"cast_sunmo_gift":
			_sim_bridge.CmdCastSunmoGiftForTeam(team)
		"call_town_guards":
			_sim_bridge.CmdCallTownGuardsForTeam(team, int(args[0]) if args.size() >= 1 else -1)
		"garrison":
			if args.size() >= 2:
				_sim_bridge.CmdGarrisonForTeam(team, _to_int32_arr(args[0]), int(args[1]))
		"ungarrison":
			if args.size() >= 1:
				_sim_bridge.CmdUngarrisonForTeam(team, int(args[0]))
		"stop":
			if args.size() >= 1:
				_sim_bridge.CmdStopForTeam(team, _to_int32_arr(args[0]))
		"patrol":
			if args.size() >= 3:
				_sim_bridge.CmdPatrolForTeam(team, _to_int32_arr(args[0]), float(args[1]), float(args[2]))
		"set_rally_point":
			if args.size() >= 3:
				_sim_bridge.CmdSetRallyPointForTeam(team, int(args[0]), float(args[1]), float(args[2]))
		_:
			return

	host_commands_received += 1
	command_routed.emit(team, key)


# =============================================================================
# 7. LIVE 1 HZ RTT PING, JITTER & BANDWIDTH TELEMETRY
# =============================================================================

func _send_ping_probes() -> void:
	var now_us := Time.get_ticks_usec()
	if _role == "client" and _peer != null:
		_rpc_ping.rpc_id(1, now_us)
	elif _role == "host" and _peer != null:
		var peers := multiplayer.get_peers()
		if not peers.is_empty():
			_rpc_host_ping.rpc(now_us)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _rpc_ping(client_ts_us: int) -> void:
	if _role != "host":
		return
	var sender := multiplayer.get_remote_sender_id()
	_rpc_pong.rpc_id(sender, client_ts_us, peer_pings.duplicate())


@rpc("authority", "call_remote", "unreliable", 1)
func _rpc_pong(client_ts_us: int, host_ping_table: Dictionary) -> void:
	if _role != "client":
		return
	var sample_ms := maxf(0.1, float(Time.get_ticks_usec() - client_ts_us) * 0.001)
	_record_rtt_sample(sample_ms)
	peer_pings = host_ping_table
	peer_pings[multiplayer.get_unique_id()] = rtt_ms
	_sync_slot_pings_from_table()
	telemetry_updated.emit(get_network_telemetry())


@rpc("authority", "call_remote", "unreliable", 1)
func _rpc_host_ping(host_ts_us: int) -> void:
	if _role != "client":
		return
	_rpc_client_pong.rpc_id(1, host_ts_us)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _rpc_client_pong(host_ts_us: int) -> void:
	if _role != "host":
		return
	var sender := multiplayer.get_remote_sender_id()
	var sample_ms := maxf(0.1, float(Time.get_ticks_usec() - host_ts_us) * 0.001)
	peer_pings[sender] = sample_ms
	_record_rtt_sample(sample_ms)
	_sync_slot_pings_from_table()
	if not in_game:
		_emit_lobby_state()
	telemetry_updated.emit(get_network_telemetry())


func _record_rtt_sample(sample_ms: float) -> void:
	if _prev_rtt_ms >= 0.0:
		var delta_j := absf(sample_ms - _prev_rtt_ms)
		jitter_ms = jitter_ms * 0.75 + delta_j * 0.25 if jitter_ms > 0.0 else delta_j
	_prev_rtt_ms = sample_ms
	rtt_ms = sample_ms if rtt_ms <= 0.0 else (rtt_ms * 0.65 + sample_ms * 0.35)
	_rtt_samples.append(sample_ms)
	if _rtt_samples.size() > 60:
		_rtt_samples.remove_at(0)


func _sync_slot_pings_from_table() -> void:
	for s in slots:
		var pid := int(s["peer_id"])
		if pid == 1:
			s["ping_ms"] = 0
		elif pid > 1 and peer_pings.has(pid):
			s["ping_ms"] = int(round(float(peer_pings[pid])))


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
	if p_rtt < 40.0:
		return "Отлично"
	if p_rtt < 90.0:
		return "Хорошо"
	if p_rtt < 160.0:
		return "Средне"
	return "Высокий пинг"


func get_quality_color(p_rtt: float) -> Color:
	if p_rtt < 40.0:
		return Color(0.28, 0.86, 0.50)
	if p_rtt < 90.0:
		return Color(0.64, 0.86, 0.34)
	if p_rtt < 160.0:
		return Color(0.92, 0.68, 0.24)
	return Color(0.90, 0.30, 0.26)


func get_network_telemetry() -> Dictionary:
	var avg_r := get_avg_rtt_ms()
	return {
		"connected": _peer != null and _role != "offline",
		"role": _role,
		"is_host": _role == "host",
		"is_client": _role == "client",
		"in_game": in_game,
		"local_team": local_team,
		"rtt_ms": snappedf(rtt_ms, 0.1),
		"avg_rtt_ms": snappedf(avg_r, 0.1),
		"jitter_ms": snappedf(jitter_ms, 0.1),
		"tx_kbps": snappedf(tx_kbps, 0.1),
		"rx_kbps": snappedf(rx_kbps, 0.1),
		"avg_snap_kbps": snappedf(get_avg_snapshot_kbps(), 0.2),
		"quality_label": get_quality_label(rtt_ms),
		"quality_color": get_quality_color(rtt_ms),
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
# 8. PUBLIC QUERIES & INTERNAL BINARY HELPERS
# =============================================================================

func get_peer_team(peer_id: int) -> int:
	for i in range(slots.size()):
		if int(slots[i]["peer_id"]) == peer_id:
			return i
	return -1


func get_local_team() -> int:
	return local_team


func is_multiplayer_active() -> bool:
	return _peer != null and _role != "offline"


func is_net_host() -> bool:
	return _role == "host" and _peer != null


func is_net_client() -> bool:
	return _role == "client" and _peer != null


func is_in_game() -> bool:
	return in_game and is_multiplayer_active()


func get_pending_match_init() -> Dictionary:
	return _pending_match_init


func _set_conn_state(state: String, detail: String) -> void:
	_conn_state = state
	connection_state_changed.emit(state, detail)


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
	_prev_units.clear()
	_prev_bldgs.clear()
	_prev_res.clear()
	_prev_animals.clear()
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


static func _sanitize_civ(civ: String) -> String:
	var c := civ.strip_edges().to_lower()
	return c if DEFAULT_CIVS.has(c) else "oda"


static func _to_int32_arr(v: Variant) -> PackedInt32Array:
	if v is PackedInt32Array:
		return v
	var out := PackedInt32Array()
	if v is Array:
		out.resize(v.size())
		for i in range(v.size()):
			out[i] = int(v[i])
	return out


static func _compress_var(v: Variant) -> PackedByteArray:
	return _compress_bytes(var_to_bytes(v))


static func _decompress_var(packed: PackedByteArray) -> Variant:
	var raw := _decompress_bytes(packed)
	if raw.is_empty():
		return null
	return bytes_to_var(raw)


static func _compress_bytes(raw: PackedByteArray) -> PackedByteArray:
	if raw.is_empty():
		return PackedByteArray()
	var comp := raw.compress(FileAccess.COMPRESSION_FASTLZ)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(comp)
	return out


static func _decompress_bytes(packed: PackedByteArray) -> PackedByteArray:
	if packed.size() < 5:
		return PackedByteArray()
	var orig_size := packed.decode_u32(0)
	if orig_size <= 0 or orig_size > 16 * 1024 * 1024:
		return PackedByteArray()
	return packed.slice(4).decompress(orig_size, FileAccess.COMPRESSION_FASTLZ)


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
