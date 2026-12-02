extends SceneTree

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Automated 2-Process Real ENet Soak Test
# Usage (run Host + Client concurrently in 2 separate headless Godot processes):
#   Host:
#     Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . -s res://tests/mp_soak_test.gd -- --role=host --port=28960 --duration=10.5
#   Client (Loopback 127.0.0.1 or Live Radmin VPN 26.107.1.227):
#     Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . -s res://tests/mp_soak_test.gd -- --role=client --host-ip=26.107.1.227 --port=28960 --duration=10.5 --require-discovery
# =============================================================================

var _role: String = "host"
var _host_ip: String = "127.0.0.1"
var _port: int = 28960
var _soak_duration: float = 10.5
var _require_discovery: bool = false
var _mount_battlefield: bool = false

var _nm: Node = null
var _sim: Node = null
var _lobby_modal: Control = null
var _battlefield: Node = null
var _world: Node = null
var _verified_feast_event: bool = false
var _feast_injected: bool = false

var _elapsed_total: float = 0.0
var _match_elapsed: float = 0.0
var _role_started: bool = false
var _match_started: bool = false
var _finished: bool = false

# Lobby handshake tracking
var _discovery_started_at: float = 0.0
var _discovered_room: Dictionary = {}
var _join_initiated: bool = false
var _client_ready_sent: bool = false
var _chat_from_peer_received: bool = false
var _host_launch_triggered: bool = false

# Gameplay replication verification (Client)
var _cmds_sent: bool = false
var _train_sent: bool = false
var _build_retry_idx: int = 0
var _build_retry_timer: float = 0.0
var _t1_villagers: PackedInt32Array = PackedInt32Array()
var _t1_tc_id: int = -1
var _cmd_unit_id: int = -1
var _cmd_unit_start_pos: Vector3 = Vector3.ZERO
var _cmd_target_pos: Vector3 = Vector3.ZERO
var _init_t1_food: int = -1
var _init_t1_pop: int = -1
var _init_t1_bldgs: int = 0
var _verified_move: bool = false
var _verified_build: bool = false
var _verified_train: bool = false
var _verified_brush: bool = false
var _verified_brush_event: bool = false
var _verified_fog: bool = false
var _verified_client_map: bool = false
var _client_map_checksum: int = 0
var _host_map_checksum: int = 0
var _host_ai_count: int = -1
var _last_tick_seen: int = -1
var _tick_regressions: int = 0
var _errors: Array[String] = []


func _initialize() -> void:
	_parse_args()
	print("[%s] Starting ENet Multiplayer Soak Test (host_ip=%s port=%d duration=%.1fs require_discovery=%s)" % [
		_role.to_upper(), _host_ip, _port, _soak_duration, str(_require_discovery)
	])

	var nm_script: Script = load("res://scripts/net/NetworkManager.gd")
	var sim_script: Script = load("res://scripts/sim/SimBridge.cs")
	var modal_script: Script = load("res://scripts/net/MultiplayerLobbyModal.gd")
	if nm_script == null or sim_script == null or modal_script == null:
		_fail("Failed to load required scripts (NetworkManager.gd / SimBridge.cs / MultiplayerLobbyModal.gd)")
		return

	_nm = root.get_node_or_null("NetworkManager")
	if _nm == null:
		_nm = nm_script.new()
		_nm.name = "NetworkManager"
		root.add_child(_nm)

	if _mount_battlefield:
		if root.get_node_or_null("GameSettings") == null:
			var gs_s: Script = load("res://scripts/render/GameSettings.gd")
			if gs_s != null:
				var gs_n: Node = gs_s.new()
				gs_n.name = "GameSettings"
				root.add_child(gs_n)
		if root.get_node_or_null("SoundManager") == null:
			var sm_s: Script = load("res://scripts/render/SoundManager.gd")
			if sm_s != null:
				var sm_n: Node = sm_s.new()
				sm_n.name = "SoundManager"
				root.add_child(sm_n)
	else:
		_sim = sim_script.new()
		_sim.name = "SimBridge"
		root.add_child(_sim)

	# Smoke-verify MultiplayerLobbyModal instantiates & binds cleanly without errors
	_lobby_modal = modal_script.new()
	_lobby_modal.name = "MultiplayerLobbyModal"
	root.add_child(_lobby_modal)
	_lobby_modal.set_network_manager(_nm)

	_nm.connection_state_changed.connect(_on_conn_state)
	_nm.lobby_state_changed.connect(_on_lobby_state)
	_nm.chat_message_received.connect(_on_chat)
	_nm.discovered_rooms_changed.connect(_on_rooms_discovered)
	_nm.match_launch_requested.connect(_on_match_launch)
	_nm.remote_snapshot_received.connect(_on_remote_snapshot)
	_nm.remote_events_received.connect(_on_remote_events)
	_nm.remote_fog_received.connect(_on_remote_fog)

	var best_addrs: Array = _nm.detect_best_addresses()
	var primary_ip: String = _nm.get_primary_share_ip()
	print("[%s] Detected %d IPv4 interface(s); primary share IP = %s (%s)" % [
		_role.to_upper(),
		best_addrs.size(),
		primary_ip,
		str(best_addrs[0].get("badge", "unknown")) if not best_addrs.is_empty() else "none"
	])


func _start_role() -> void:
	_role_started = true
	_lobby_modal.set_network_manager(_nm)
	_lobby_modal.open_modal()
	_lobby_modal.close_modal()
	if _role == "host":
		var err: Error = _nm.host_room("Sengoku 4K Radmin Soak", "HostOda", _port, "oda", false)
		if err != OK:
			_fail("host_room failed with error %d on port %d" % [err, _port])
			return
		# Pure 1v1 PvP mode ("Убрать ИИ ботов")
		_nm.set_ai_bots_enabled(false)
		_nm.set_match_seed(424242)
		print("[HOST] Listening on UDP %d (ENet RANGE_CODER) + UDP 28961 discovery beacon active" % _port)
	else:
		var derr: Error = _nm.start_discovery()
		_discovery_started_at = 0.0
		print("[CLIENT] Discovery listener started (err=%d); waiting up to 2.5s for UDP 28961 beacon..." % derr)


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.substr(7).strip_edges().to_lower()
		elif arg.begins_with("--host-ip="):
			_host_ip = arg.substr(10).strip_edges()
		elif arg.begins_with("--port="):
			_port = clampi(int(arg.substr(7)), 1024, 65535)
		elif arg.begins_with("--duration="):
			_soak_duration = clampf(float(arg.substr(11)), 2.0, 60.0)
		elif arg == "--require-discovery":
			_require_discovery = true
		elif arg == "--mount-battlefield":
			_mount_battlefield = true


func _process(delta: float) -> bool:
	if _finished:
		return true

	if not _role_started:
		_start_role()
		if _finished:
			return true

	var dt := minf(delta, 0.05)
	_elapsed_total += dt

	# Hard safety timeout so CI/soak never hangs
	if _elapsed_total > _soak_duration + 22.0:
		_fail("Timeout after %.1fs (match_started=%s)" % [_elapsed_total, str(_match_started)])
		return true

	if _role == "client" and not _join_initiated:
		_discovery_started_at += dt
		if not _discovered_room.is_empty() or _discovery_started_at >= 2.5:
			_join_initiated = true
			if _discovered_room.is_empty() and _require_discovery:
				_errors.append("UDP 28961 discovery did not receive Host beacon within 2.5s")
			_nm.stop_discovery()
			print("[CLIENT] Joining ENet server at %s:%d (discovered=%s)..." % [_host_ip, _port, str(not _discovered_room.is_empty())])
			var jerr: Error = _nm.join_room(_host_ip, _port, "ClientTakeda", "takeda")
			if jerr != OK:
				_fail("join_room failed with error %d" % jerr)
				return true

	if _match_started:
		_match_elapsed += dt
		if _role == "host":
			if not _mount_battlefield:
				var snap: Dictionary = _sim.PollSnapshot()
				var evs: Array = _sim.GetEvents()
				if not _feast_injected and _match_elapsed >= 1.5:
					_feast_injected = true
					evs.append({
						"type": "demon_feast_kill",
						"team": 0,
						"pos": Vector3(0.0, 1.0, 0.0),
						"entity_id": -1,
						"detail": "demon_jorogumo",
					})
				_nm.host_broadcast_snapshot(snap, evs, _sim)
			elif not _feast_injected and _match_elapsed >= 1.5 and _sim != null:
				_feast_injected = true
				var feast_ev := [{
					"type": "demon_feast_kill",
					"team": 0,
					"pos": Vector3(0.0, 1.0, 0.0),
					"entity_id": -1,
					"detail": "demon_jorogumo",
				}]
				_nm.host_broadcast_snapshot(_sim.PollSnapshot(), feast_ev, _sim, true)
			# Host stays alive 1.5s longer than Client so Client finishes cleanly
			if _match_elapsed >= _soak_duration + 1.5:
				_conclude_host()
				return true
		else:
			if _match_elapsed >= _soak_duration:
				_conclude_client()
				return true

	return false


func _on_conn_state(state: String, detail: String) -> void:
	print("[%s] State -> %s (%s)" % [_role.to_upper(), state, detail])


func _on_rooms_discovered(rooms: Array) -> void:
	if _role != "client" or rooms.is_empty():
		return
	for r in rooms:
		if int(r.get("port", 0)) == _port:
			_discovered_room = r
			print("[CLIENT] Discovered room via UDP 28961: '%s' host=%s ip=%s:%d players=%d/%d" % [
				str(r.get("room_name", "")),
				str(r.get("host_name", "")),
				str(r.get("host_ip", "")),
				int(r.get("port", 0)),
				int(r.get("players", 0)),
				int(r.get("max_players", 0)),
			])
			break


func _on_lobby_state(state: Dictionary) -> void:
	if _match_started:
		return
	var sl: Array = state.get("slots", [])

	if _role == "client":
		var my_team := int(state.get("local_team", -1))
		if my_team >= 1 and not _client_ready_sent:
			_client_ready_sent = true
			print("[CLIENT] Assigned slot team=%d; selecting clan 'takeda', sending chat & toggling Ready" % my_team)
			_nm.set_local_civ("takeda")
			_nm.send_chat("Привет от клана Такэда!")
			_nm.set_local_ready(true)
	else:
		# Host checks if Client joined slot 1, chose 'takeda', and is Ready
		if sl.size() >= 2 and not _host_launch_triggered:
			var s1: Dictionary = sl[1]
			var client_in := int(s1.get("peer_id", 0)) > 1
			var client_ready := bool(s1.get("ready", false))
			var client_takeda := str(s1.get("civ", "")) == "takeda"
			if client_in and client_ready and client_takeda and _chat_from_peer_received:
				_host_launch_triggered = true
				_nm.send_chat("В бой, клан Такэда!")
				print("[HOST] Client Ready (civ=takeda, chat verified). Launching pure 1v1 PvP match (AI bots OFF)!")
				_nm.launch_match()


func _on_chat(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	print("[%s] Chat [%s] <%s t=%d>: %s" % [_role.to_upper(), ts, sender_name, sender_team, text])
	if _role == "host" and sender_team == 1:
		_chat_from_peer_received = true
		# Re-check launch condition in case Ready arrived right before Chat
		_on_lobby_state(_nm.get_lobby_state())
	elif _role == "client" and sender_team == 0:
		_chat_from_peer_received = true


func _on_match_launch(init_dict: Dictionary) -> void:
	_match_started = true
	_match_elapsed = 0.0
	var slot_civs: PackedStringArray = init_dict.get("slot_civs", PackedStringArray(["oda", "takeda", "tokugawa", "iga", "uesugi"]))
	var human_teams: PackedInt32Array = init_dict.get("human_teams", PackedInt32Array([0, 1]))
	var active_teams: PackedInt32Array = init_dict.get("active_teams", PackedInt32Array([0, 1]))
	var player_names: PackedStringArray = init_dict.get("player_names", PackedStringArray(["HostOda", "ClientTakeda", "", "", ""]))
	var map_players := int(init_dict.get("map_player_count", 2))
	var diff := str(init_dict.get("difficulty", "normal"))
	var seed_val := int(init_dict.get("seed", 424242))
	var rev := bool(init_dict.get("reveal_map", false))
	var your_team := int(init_dict.get("your_team", 0))

	if _mount_battlefield:
		var bf_scene: PackedScene = load("res://scenes/main_battlefield.tscn")
		if bf_scene == null:
			_fail("Failed to load res://scenes/main_battlefield.tscn")
			return
		var t0_us := Time.get_ticks_usec()
		_battlefield = bf_scene.instantiate()
		root.add_child(_battlefield)
		var boot_ms := float(Time.get_ticks_usec() - t0_us) * 0.001
		_world = _battlefield.get_node_or_null("WorldController")
		if _world == null or _world.sim_bridge == null:
			_fail("main_battlefield.tscn missing WorldController or sim_bridge")
			return
		_sim = _world.sim_bridge
		var w_team := int(_world.local_team)
		if w_team != your_team:
			_errors.append("WorldController.local_team=%d does not match your_team=%d" % [w_team, your_team])
		if _role == "host":
			_host_ai_count = int(_sim.GetAiCount())
			_host_map_checksum = int(_sim.GetMapChecksum())
			print("[HOST] Mounted FULL main_battlefield.tscn in %.1f ms (local_team=%d ai_count=%d checksum=%d)" % [
				boot_ms, w_team, _host_ai_count, _host_map_checksum
			])
			if _host_ai_count != 0:
				_errors.append("Expected 0 AI bots in pure 1v1 PvP, got %d" % _host_ai_count)
		else:
			_client_map_checksum = int(_sim.GetMapChecksum())
			var heights: PackedFloat32Array = _sim.GetMapHeights()
			var fords: Array = _sim.GetFords()
			var base1: Vector3 = _world.get_local_base_position()
			var cam_n := _battlefield.get_node_or_null("RtsCameraInput")
			var cam_tgt: Vector3 = cam_n.cam_target if (cam_n != null and "cam_target" in cam_n) else base1
			var cam_dist_to_base := Vector2(cam_tgt.x - base1.x, cam_tgt.z - base1.z).length()
			_verified_client_map = (
				bool(_sim.IsClientMapOnly())
				and not bool(_sim.IsMatchRunning())
				and heights.size() == 40000
				and fords.size() >= 3
				and base1.length() > 10.0
				and cam_dist_to_base < 15.0
			)
			print("[CLIENT] Mounted FULL main_battlefield.tscn in %.1f ms (local_team=%d client_only=%s base1=%s cam_dist=%.1fm checksum=%d)" % [
				boot_ms, w_team, str(_sim.IsClientMapOnly()), str(base1), cam_dist_to_base, _client_map_checksum
			])
			if not _verified_client_map:
				_errors.append("Client full WorldController deterministic map / camera check failed")
		return

	if _role == "host":
		_sim.StartMultiplayerMatch(slot_civs, human_teams, active_teams, player_names, 0, diff, seed_val, rev)
		_nm.bind_sim_bridge(_sim)
		_host_ai_count = int(_sim.GetAiCount())
		_host_map_checksum = int(_sim.GetMapChecksum())
		var snap0: Dictionary = _sim.PollSnapshot()
		print("[HOST] Match started: seed=%d map_players=%d ai_count=%d checksum=%d units=%d bldgs=%d res=%d" % [
			seed_val, map_players, _host_ai_count, _host_map_checksum,
			int(snap0.get("unit_count", 0)), int(snap0.get("building_count", 0)), int(snap0.get("resource_count", 0))
		])
		if _host_ai_count != 0:
			_errors.append("Expected 0 AI bots in pure 1v1 PvP, got %d" % _host_ai_count)
		_nm.host_broadcast_snapshot(snap0, _sim.GetEvents(), _sim, true)
	else:
		var t0_us := Time.get_ticks_usec()
		_sim.InitClientDeterministicMap(slot_civs, map_players, your_team, seed_val, rev)
		var gen_ms := float(Time.get_ticks_usec() - t0_us) * 0.001
		_nm.bind_sim_bridge(_sim)
		_client_map_checksum = int(_sim.GetMapChecksum())
		var heights: PackedFloat32Array = _sim.GetMapHeights()
		var fords: Array = _sim.GetFords()
		var base1: Vector3 = _sim.GetBasePosition(your_team)
		_verified_client_map = (
			bool(_sim.IsClientMapOnly())
			and not bool(_sim.IsMatchRunning())
			and heights.size() == 40000
			and fords.size() >= 3
			and base1.length() > 10.0
		)
		print("[CLIENT] Deterministic map built in %.2f ms (client_only=%s heights=%d fords=%d base1=%s checksum=%d)" % [
			gen_ms, str(_sim.IsClientMapOnly()), heights.size(), fords.size(), str(base1), _client_map_checksum
		])
		if not _verified_client_map:
			_errors.append("Client deterministic map verification failed")


func _on_remote_events(events: Array) -> void:
	for ev in events:
		var ev_type := str(ev.get("type", ""))
		if ev_type == "brush_bloom" and int(ev.get("team", -1)) == 1:
			_verified_brush_event = true
		elif ev_type == "demon_feast_kill":
			_verified_feast_event = true


func _on_remote_fog(fog_ver: int, fog_bytes: PackedByteArray) -> void:
	var vis_cells := 0
	for b in fog_bytes:
		if b == 2:
			vis_cells += 1
	if fog_bytes.size() == 40000 and vis_cells > 50 and _sim.GetFogBytes(1).size() == 40000:
		_verified_fog = true
	if _nm.fog_updates_received <= 2:
		print("[CLIENT] Fog-of-War RLE update #%d (ver=%d bytes=%d visible_cells=%d)" % [
			_nm.fog_updates_received, fog_ver, fog_bytes.size(), vis_cells
		])


func _on_remote_snapshot(snap: Dictionary) -> void:
	var tk := int(snap.get("tick", -1))
	if _last_tick_seen >= 0 and tk < _last_tick_seen:
		_tick_regressions += 1
	_last_tick_seen = tk

	var u_ids: PackedInt32Array = snap.get("unit_ids", PackedInt32Array())
	var u_kinds: PackedInt32Array = snap.get("unit_kinds", PackedInt32Array())
	var u_teams: PackedInt32Array = snap.get("unit_teams", PackedInt32Array())
	var u_pos: PackedVector3Array = snap.get("unit_positions", PackedVector3Array())
	var u_orders: PackedInt32Array = snap.get("unit_orders", PackedInt32Array())
	var b_ids: PackedInt32Array = snap.get("bldg_ids", PackedInt32Array())
	var b_kinds: PackedInt32Array = snap.get("bldg_kinds", PackedInt32Array())
	var b_teams: PackedInt32Array = snap.get("bldg_teams", PackedInt32Array())
	var players: Array = snap.get("players", [])

	var p1: Dictionary = {}
	for p in players:
		if int(p.get("team", -1)) == 1:
			p1 = p
			break

	var cur_t1_bldgs := 0
	for i in range(b_ids.size()):
		if b_teams[i] == 1:
			cur_t1_bldgs += 1

	# Issue real gameplay commands + 1 spoofed anti-cheat probe once initial snapshot arrives
	if not _cmds_sent and u_ids.size() > 0 and b_ids.size() > 0 and not p1.is_empty():
		var t1_combat_unit := -1
		var t1_combat_pos := Vector3.ZERO
		var t1_vills := PackedInt32Array()
		var t0_unit := -1
		for i in range(u_ids.size()):
			if u_teams[i] == 1:
				if u_kinds[i] == 0: # UnitKind.Villager == 0
					t1_vills.append(u_ids[i])
				elif t1_combat_unit < 0:
					t1_combat_unit = u_ids[i]
					t1_combat_pos = u_pos[i]
			elif u_teams[i] == 0 and t0_unit < 0:
				t0_unit = u_ids[i]
		var t1_tc := -1
		for i in range(b_ids.size()):
			if b_teams[i] == 1 and b_kinds[i] == 0: # BuildingKind.TownCenter == 0
				t1_tc = b_ids[i]
				break

		if t1_combat_unit >= 0 and t1_vills.size() >= 1 and t1_tc >= 0:
			_cmds_sent = true
			_t1_villagers = t1_vills
			_t1_tc_id = t1_tc
			_cmd_unit_id = t1_combat_unit
			_cmd_unit_start_pos = t1_combat_pos
			_init_t1_bldgs = cur_t1_bldgs
			var base1: Vector3 = _sim.GetBasePosition(1)
			_cmd_target_pos = Vector3(base1.x - 12.0, base1.y, base1.z + 12.0)

			print("[CLIENT] Sending real gameplay commands for team 1: CmdMove(samurai=%d), CmdBuild(house with %d vills), CmdCastBrush(bloom)" % [t1_combat_unit, t1_vills.size()])
			_nm.send_cmd("move", [PackedInt32Array([t1_combat_unit]), _cmd_target_pos.x, _cmd_target_pos.z, false])
			_nm.send_cmd("build", [t1_vills, "house", base1.x - 8.5, base1.z + 2.5, 0.0])
			_nm.send_cmd("cast_brush", ["bloom", base1.x, base1.z])
			if t0_unit >= 0:
				# Anti-cheat probe: Client (team 1) attempts to move Host's team-0 unit -> MUST be rejected by Host!
				_nm.send_cmd("move", [PackedInt32Array([t0_unit]), 0.0, 0.0, false])

	# Verify replicated effects from Host back on Client snapshots!
	if _cmds_sent:
		for i in range(u_ids.size()):
			if u_ids[i] == _cmd_unit_id:
				var moved_dist := u_pos[i].distance_to(_cmd_unit_start_pos)
				if moved_dist > 1.0 or u_orders[i] == 1:
					_verified_move = true
				break

		if cur_t1_bldgs > _init_t1_bldgs:
			_verified_build = true
		elif not _verified_build and _build_retry_idx < 3:
			_build_retry_timer += 0.067
			if _build_retry_timer >= 0.6:
				_build_retry_timer = 0.0
				_build_retry_idx += 1
				var base1: Vector3 = _sim.GetBasePosition(1)
				var offsets := [Vector2(-2.5, 8.5), Vector2(8.5, -2.5), Vector2(-10.0, 9.0)]
				var off: Vector2 = offsets[mini(_build_retry_idx - 1, offsets.size() - 1)]
				_nm.send_cmd("build", [_t1_villagers, "house", base1.x + off.x, base1.z + off.y, 0.0])

		if not p1.is_empty():
			if float(p1.get("bloom_cd", 0.0)) > 0.1 or _verified_brush_event:
				_verified_brush = true
			var cur_pop := int(p1.get("pop", 0))
			var cur_cap := int(p1.get("pop_cap", 5))
			# As soon as House completes (PopCap 5 -> 10), queue a Villager at Team-1 Town Center!
			if not _train_sent and cur_cap > cur_pop and _t1_tc_id >= 0:
				_train_sent = true
				_init_t1_food = int(p1.get("food", 0))
				_init_t1_pop = cur_pop
				print("[CLIENT] House completed (PopCap=%d)! Sending CmdTrain(tc=%d, villager)" % [cur_cap, _t1_tc_id])
				_nm.send_cmd("train", [_t1_tc_id, "villager"])
			if _train_sent and (int(p1.get("food", 0)) <= _init_t1_food - 40 or cur_pop > _init_t1_pop):
				_verified_train = true


func _conclude_host() -> void:
	_finished = true
	var tel: Dictionary = _nm.get_network_telemetry()
	var cmds_t1 := int(_sim.GetCommandsExecutedForTeam(1))
	var rejected := int(_sim.GetRejectedTeamCommands())
	if int(tel.get("snapshots_sent", 0)) < 120:
		_errors.append("Host sent fewer than 120 snapshots (%d)" % int(tel.get("snapshots_sent", 0)))
	if cmds_t1 < 4:
		_errors.append("Expected >=4 executed commands (move+build+train+brush) for team 1 on Host, got %d" % cmds_t1)
	if rejected < 1:
		_errors.append("Expected >=1 anti-cheat rejected cross-team command on Host, got %d" % rejected)
	if not _chat_from_peer_received:
		_errors.append("Host did not receive lobby chat from Client")

	var status := "PASS" if _errors.is_empty() else "FAIL"
	print("[HOST_RESULT %s] SnapshotsSent=%d AvgSnapBW=%.2fKB/s AvgRTT=%.2fms Jitter=%.2fms CmdsRouted=%d Team1Executed=%d AntiCheatRejected=%d AiCount=%d MapChecksum=%d Errors=%d" % [
		status,
		int(tel.get("snapshots_sent", 0)),
		float(tel.get("avg_snap_kbps", 0.0)),
		float(tel.get("avg_rtt_ms", 0.0)),
		float(tel.get("jitter_ms", 0.0)),
		int(tel.get("commands_routed", 0)),
		cmds_t1,
		rejected,
		_host_ai_count,
		_host_map_checksum,
		_errors.size(),
	])
	for e in _errors:
		print("[HOST_ERROR] %s" % e)
	_sim.StopMatch()
	_nm.leave_room()
	quit(0 if _errors.is_empty() else 1)


func _conclude_client() -> void:
	_finished = true
	var tel: Dictionary = _nm.get_network_telemetry()
	var snaps_rx := int(tel.get("snapshots_received", 0))
	var kfs := int(tel.get("keyframes_received", 0))
	var deltas := int(tel.get("deltas_received", 0))
	if snaps_rx < 120:
		_errors.append("Expected >=120 snapshots received on Client, got %d" % snaps_rx)
	if kfs < 2:
		_errors.append("Expected >=2 periodic keyframes, got %d" % kfs)
	if deltas < 100:
		_errors.append("Expected >=100 delta snapshots, got %d" % deltas)
	if not _verified_client_map:
		_errors.append("Client deterministic map generation check failed")
	if not _verified_move:
		_errors.append("CmdMove replication check failed")
	if not _verified_build:
		_errors.append("CmdBuild(house) replication check failed")
	if not _verified_train:
		_errors.append("CmdTrain replication check failed")
	if not _verified_brush:
		_errors.append("CmdCastBrush replication check failed")
	if not _verified_fog:
		_errors.append("Per-team RLE Fog-of-War replication check failed")
	if not _verified_feast_event:
		_errors.append("demon_feast_kill reliable event replication check failed")
	if _mount_battlefield and _world != null:
		var w_snap: Dictionary = _world.latest_snapshot
		if int(w_snap.get("unit_count", 0)) < 5 or (_world.fog_bytes as PackedByteArray).size() != 40000:
			_errors.append("Client WorldController did not sync remote snapshot/fog into live world pools")
	if _tick_regressions > 0:
		_errors.append("Detected %d tick regressions / out-of-order snapshots" % _tick_regressions)
	if not _chat_from_peer_received:
		_errors.append("Client did not receive Host lobby chat reply")

	var status := "PASS" if _errors.is_empty() else "FAIL"
	print("[CLIENT_RESULT %s] HostIP=%s:%d FullWorld=%s Discovery=%s Snapshots=%d(KF=%d,Delta=%d) AvgSnapBW=%.2fKB/s AvgRTT=%.2fms Jitter=%.2fms Quality=%s FogUpdates=%d FeastEvent=%s MapChecksum=%d Cmds=(move:%s,build:%s,train:%s,brush:%s) TickRegressions=%d Errors=%d" % [
		status,
		_host_ip,
		_port,
		str(_mount_battlefield),
		str(not _discovered_room.is_empty()),
		snaps_rx,
		kfs,
		deltas,
		float(tel.get("avg_snap_kbps", 0.0)),
		float(tel.get("avg_rtt_ms", 0.0)),
		float(tel.get("jitter_ms", 0.0)),
		str(tel.get("quality_label", "")),
		int(tel.get("fog_updates_received", 0)),
		str(_verified_feast_event),
		_client_map_checksum,
		str(_verified_move),
		str(_verified_build),
		str(_verified_train),
		str(_verified_brush),
		_tick_regressions,
		_errors.size(),
	])
	for e in _errors:
		print("[CLIENT_ERROR] %s" % e)
	_nm.leave_room()
	quit(0 if _errors.is_empty() else 1)


func _fail(msg: String) -> void:
	_finished = true
	print("[%s_RESULT FAIL] %s" % [_role.to_upper(), msg])
	if _sim != null:
		_sim.StopMatch()
	if _nm != null:
		_nm.leave_room()
	quit(1)
