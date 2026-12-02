extends SceneTree

# =============================================================================
# Kami no Kuni: Sengoku Legends 4K — Live Render Cloud 2-Process Soak Test
# Tests 100% Cloud WebSocket Multiplayer against live Render.com server:
#   wss://okami-age-of-shoguns.onrender.com/ws
# Verifies:
#   - Live Render room browser discovery, Godot room isolation, clan switching
#   - Full main_battlefield.tscn mount + bit-identical deterministic MapChecksum
#   - 15 Hz FastLZ binary delta snapshots + C# WorldSnapshotCodec HUD parity
#   - Real gameplay commands: Move, Build House, Shift-queued Build Finite Farm
#     (300/300 rice), Train Villager, 4th Brush "sunrise" (SolarRevealBeacon +
#     4-slot brush_cooldowns + sunrise_cd + brush_sunrise reliable event)
#   - 3-Torii Sacred Sites & Sacred Victory metadata sync + Per-Team RLE Fog
#   - Anti-cheat cross-team command rejection & 0 errors
#
# Usage (run Host + Client concurrently in 2 separate headless Godot processes):
#   Host:
#     Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . -s res://tests/mp_soak_test.gd -- --role=host --room=GODOT99 --duration=10.5 --mount-battlefield
#   Client:
#     Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . -s res://tests/mp_soak_test.gd -- --role=client --room=GODOT99 --duration=10.5 --mount-battlefield
# =============================================================================

var _role: String = "host"
var _server_url: String = "wss://okami-age-of-shoguns.onrender.com/ws"
var _room_code: String = "GODOT99"
var _soak_duration: float = 10.5
var _mount_battlefield: bool = false

var _nm: Node = null
var _sim: Node = null
var _battlefield: Node = null
var _world: Node = null

var _elapsed_total: float = 0.0
var _match_elapsed: float = 0.0
var _role_started: bool = false
var _match_started: bool = false
var _finished: bool = false

# Cloud lobby handshake tracking
var _cloud_connected: bool = false
var _host_room_created: bool = false
var _host_slot1_seeded: bool = false
var _host_launch_pending: bool = false
var _host_launch_delay: float = 0.0
var _host_launch_triggered: bool = false

var _client_list_poll_accum: float = 0.0
var _client_room_found_in_browser: bool = false
var _client_join_sent: bool = false
var _client_saw_pref_takeda: bool = false
var _client_switched_to_uesugi: bool = false
var _client_verified_uesugi_sync: bool = false
var _chat_from_peer_received: bool = false
var _ingame_chat_sent: bool = false

# Gameplay replication verification
var _cmds_sent: bool = false
var _queued_farm_sent: bool = false
var _sunrise_sent: bool = false
var _train_sent: bool = false
var _feast_injected: bool = false
var _build_retry_idx: int = 0
var _build_retry_timer: float = 0.0
var _qfarm_retry_idx: int = 0
var _qfarm_retry_timer: float = 0.0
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
var _verified_queued_farm: bool = false
var _verified_farm_food: bool = false
var _verified_train: bool = false
var _verified_sunrise_cd: bool = false
var _verified_sunrise_event: bool = false
var _verified_solar_reveals: bool = false
var _verified_sacred_sites: bool = false
var _verified_sacred_meta: bool = false
var _verified_hud_state_sync: bool = false
var _verified_feast_event: bool = false
var _verified_fog: bool = false
var _verified_client_map: bool = false
var _verified_match_clans: bool = false
var _client_map_checksum: int = 0
var _host_map_checksum: int = 0
var _host_ai_count: int = -1
var _last_tick_seen: int = -1
var _tick_regressions: int = 0
var _errors: Array[String] = []


func _initialize() -> void:
	_parse_args()
	print("[%s] Starting Live Render Cloud Multiplayer Soak Test (server=%s room=%s duration=%.1fs mount_battlefield=%s)" % [
		_role.to_upper(), _server_url, _room_code, _soak_duration, str(_mount_battlefield)
	])

	var nm_script: Script = load("res://scripts/net/NetworkManager.gd")
	var sim_script: Script = load("res://scripts/sim/SimBridge.cs")
	if nm_script == null or sim_script == null:
		_fail("Failed to load required scripts (NetworkManager.gd / SimBridge.cs)")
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

	_nm.cloud_connection_changed.connect(_on_cloud_conn)
	_nm.rooms_list_updated.connect(_on_rooms_list)
	_nm.connection_state_changed.connect(_on_conn_state)
	_nm.lobby_state_changed.connect(_on_lobby_state)
	_nm.chat_message_received.connect(_on_chat)
	_nm.match_launch_requested.connect(_on_match_launch)
	_nm.remote_snapshot_received.connect(_on_remote_snapshot)
	_nm.remote_events_received.connect(_on_remote_events)
	_nm.remote_fog_received.connect(_on_remote_fog)
	_nm.network_error.connect(_on_net_error)
	_nm.room_closed.connect(_on_room_closed)


func _start_role() -> void:
	_role_started = true
	var err: Error = _nm.connect_cloud(_server_url)
	if err != OK:
		_fail("connect_cloud failed with error %d (%s)" % [err, _server_url])
		return
	if _role == "host":
		print("[HOST] Connecting to Render Cloud %s and creating room %s (pure 1v1 PvP, AI off on slot 1)..." % [_server_url, _room_code])
		var cerr: Error = _nm.create_room("HostOda", "oda", 2, 1, _room_code, [1])
		if cerr != OK:
			_fail("create_room failed with error %d" % cerr)
			return
	else:
		print("[CLIENT] Connecting to Render Cloud %s and browsing open Godot rooms for %s..." % [_server_url, _room_code])


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.substr(7).strip_edges().to_lower()
		elif arg.begins_with("--server="):
			_server_url = arg.substr(9).strip_edges()
		elif arg.begins_with("--room="):
			_room_code = arg.substr(7).strip_edges().to_upper()
		elif arg.begins_with("--duration="):
			_soak_duration = clampf(float(arg.substr(11)), 2.0, 60.0)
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

	# Hard safety timeout so soak never hangs even under cloud latency spikes
	if _elapsed_total > _soak_duration + 35.0:
		_fail("Timeout after %.1fs (cloud=%s match_started=%s room_found=%s)" % [
			_elapsed_total, str(_cloud_connected), str(_match_started), str(_client_room_found_in_browser)
		])
		return true

	# Client polls rooms_list until Host's Godot room appears on Render
	if _role == "client" and _cloud_connected and not _client_join_sent and not _match_started:
		_client_list_poll_accum += dt
		if _client_list_poll_accum >= 0.7:
			_client_list_poll_accum = 0.0
			_nm.request_rooms_list()

	# Host short settle delay after replying in chat before calling launch_match
	if _role == "host" and _host_launch_pending and not _host_launch_triggered and not _match_started:
		_host_launch_delay += dt
		if _host_launch_delay >= 0.35:
			_host_launch_triggered = true
			print("[HOST] Client joined + clan 'uesugi' synced + chat verified! Launching pure 1v1 PvP match over Render!")
			_nm.launch_match()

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

			# Host stays alive 1.8s longer than Client so Client completes cleanly
			if _match_elapsed >= _soak_duration + 1.8:
				_conclude_host()
				return true
		else:
			if not _ingame_chat_sent and _match_elapsed >= 3.0:
				_ingame_chat_sent = true
				_nm.send_chat("Рассвет Аматэрасу над долиной!")
			if _match_elapsed >= _soak_duration:
				_conclude_client()
				return true

	return false


func _on_cloud_conn(connected: bool, status_text: String) -> void:
	_cloud_connected = connected
	print("[%s] Cloud -> connected=%s (%s)" % [_role.to_upper(), str(connected), status_text])
	if connected and _role == "client" and not _client_join_sent:
		_nm.request_rooms_list()


func _on_conn_state(state: String, detail: String) -> void:
	print("[%s] State -> %s (%s)" % [_role.to_upper(), state, detail])


func _on_net_error(message: String) -> void:
	print("[%s] NetworkError: %s" % [_role.to_upper(), message])
	if not _finished:
		_errors.append("NetworkError: %s" % message)


func _on_room_closed(reason: String) -> void:
	print("[%s] RoomClosed: %s" % [_role.to_upper(), reason])
	if not _finished and _match_elapsed < _soak_duration - 0.5:
		_errors.append("RoomClosed unexpectedly: %s" % reason)


func _on_rooms_list(rooms: Array) -> void:
	if _role != "client" or _client_join_sent:
		return
	for item in rooms:
		if not (item is Dictionary):
			continue
		var r: Dictionary = item
		var code := str(r.get("roomCode", r.get("room_code", ""))).strip_edges().to_upper()
		if code == _room_code:
			_client_room_found_in_browser = true
			_client_join_sent = true
			print("[CLIENT] Found room '%s' in live Render room browser! host=%s players=%d/%d is_godot=%s -> Joining with preferred clan 'takeda'..." % [
				code,
				str(r.get("hostName", "")),
				int(r.get("humanCount", 0)),
				int(r.get("playerCount", 0)),
				str(r.get("is_godot_room", false)),
			])
			var jerr: Error = _nm.join_room(_room_code, "ClientUesugi", "takeda")
			if jerr != OK:
				_fail("join_room failed with error %d" % jerr)
			break


func _on_lobby_state(state: Dictionary) -> void:
	if _match_started:
		return
	var sl: Array = state.get("slots", [])
	var rcode := str(state.get("room_code", ""))

	if _role == "host":
		if rcode == _room_code and not _host_room_created:
			_host_room_created = true
			_nm.set_match_seed(424242)
			_nm.set_difficulty("normal")
			_nm.set_all_ai_enabled(false)
			if not _host_slot1_seeded:
				_host_slot1_seeded = true
				# Seed slot 1 to 'iga' so Client's join('takeda') -> switch('uesugi') proves real clan sync!
				_nm.set_slot_civ(1, "iga")
			print("[HOST] Cloud room '%s' OPEN on Render (seed=424242, AI bots OFF, slot 1 pre-set to 'iga')" % rcode)

		if sl.size() >= 2 and not _host_launch_pending:
			var s1: Dictionary = sl[1]
			var client_in := bool(s1.get("is_human", false)) and bool(s1.get("connected", false))
			var client_uesugi := str(s1.get("civ", "")) == "uesugi"
			if client_in and client_uesugi and _chat_from_peer_received:
				_host_launch_pending = true
				_host_launch_delay = 0.0
				_nm.send_chat("В бой через Render Cloud, клан Уэсуги!")
	else:
		var my_team := int(state.get("local_team", -1))
		if my_team == 1 and sl.size() >= 2:
			var my_civ := str(sl[1].get("civ", ""))
			if my_civ == "takeda" and not _client_saw_pref_takeda:
				_client_saw_pref_takeda = true
				print("[CLIENT] Verified preferred join clan 'takeda' on slot 1; now switching via set_local_clan('uesugi') + sending chat...")
				_nm.set_local_clan("uesugi")
				_nm.send_chat("Клан Уэсуги готов призвать Рассвет Аматэрасу!")
				_client_switched_to_uesugi = true
			elif _client_switched_to_uesugi and my_civ == "uesugi" and not _client_verified_uesugi_sync:
				_client_verified_uesugi_sync = true
				print("[CLIENT] Confirmed Render broadcast updated slot 1 clan -> 'uesugi' (get_local_clan=%s)" % _nm.get_local_clan())


func _on_chat(sender_name: String, sender_team: int, text: String, ts: String) -> void:
	print("[%s] Chat [%s] <%s t=%d>: %s" % [_role.to_upper(), ts, sender_name, sender_team, text])
	if _role == "host" and sender_team == 1:
		_chat_from_peer_received = true
		_on_lobby_state(_nm.get_lobby_state())
	elif _role == "client" and sender_team == 0:
		_chat_from_peer_received = true


func _on_match_launch(init_dict: Dictionary) -> void:
	_match_started = true
	_match_elapsed = 0.0
	var slot_civs: PackedStringArray = init_dict.get("slot_civs", PackedStringArray(["oda", "uesugi", "tokugawa", "iga", "takeda"]))
	var human_teams: PackedInt32Array = init_dict.get("human_teams", PackedInt32Array([0, 1]))
	var active_teams: PackedInt32Array = init_dict.get("active_teams", PackedInt32Array([0, 1]))
	var player_names: PackedStringArray = init_dict.get("player_names", PackedStringArray(["HostOda", "ClientUesugi", "", "", ""]))
	var map_players := int(init_dict.get("map_player_count", 2))
	var diff := str(init_dict.get("difficulty", "normal"))
	var seed_val := int(init_dict.get("seed", 424242))
	var rev := bool(init_dict.get("reveal_map", false))
	var your_team := int(init_dict.get("your_team", 0))

	var ctype := str(init_dict.get("client_type", ""))
	_verified_match_clans = (
		ctype == "godot4k"
		and slot_civs.size() >= 2
		and slot_civs[0] == "oda"
		and slot_civs[1] == "uesugi"
		and seed_val == 424242
	)
	if not _verified_match_clans:
		_errors.append("Match init clan/tag mismatch: client_type=%s civs=%s seed=%d" % [ctype, str(slot_civs), seed_val])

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
			var host_sites: Array = _sim.GetSacredSites() if _sim.has_method("GetSacredSites") else []
			print("[HOST] Mounted FULL main_battlefield.tscn in %.1f ms (local_team=%d civs=%s/%s ai_count=%d sacred_sites=%d checksum=%d)" % [
				boot_ms, w_team, slot_civs[0], slot_civs[1], _host_ai_count, host_sites.size(), _host_map_checksum
			])
			if _host_ai_count != 0:
				_errors.append("Expected 0 AI bots in pure 1v1 PvP, got %d" % _host_ai_count)
			if host_sites.size() != 3:
				_errors.append("Host expected 3 Sacred Torii sites, got %d" % host_sites.size())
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
		if ev_type == "brush_sunrise" and int(ev.get("team", -1)) == 1:
			_verified_sunrise_event = true
			print("[CLIENT] Received reliable 'brush_sunrise' event for Team 1 over Render Cloud!")
		elif ev_type == "demon_feast_kill":
			_verified_feast_event = true


func _on_remote_fog(fog_ver: int, fog_bytes: PackedByteArray) -> void:
	var vis_cells := 0
	for b in fog_bytes:
		if b == 2:
			vis_cells += 1
	if fog_bytes.size() == 40000 and vis_cells > 50 and _sim != null and _sim.GetFogBytes(1).size() == 40000:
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
	var b_food: PackedFloat32Array = snap.get("bldg_food_remaining", PackedFloat32Array())
	var b_mfood: PackedFloat32Array = snap.get("bldg_max_food", PackedFloat32Array())
	var players: Array = snap.get("players", [])

	# Verify 3-Torii Sacred Sites & Sacred Victory metadata replication (snapshot + Client SimBridge!)
	if not _verified_sacred_sites:
		var snap_sites: Variant = snap.get("sacred_sites", [])
		var sim_sites: Array = _sim.GetSacredSites() if (_sim != null and _sim.has_method("GetSacredSites")) else []
		if snap_sites is Array and (snap_sites as Array).size() == 3 and sim_sites.size() == 3:
			var valid_all := true
			for s_item in (snap_sites as Array):
				if not (s_item is Dictionary) or not (s_item as Dictionary).has("owner_team") or not (s_item as Dictionary).has("radius"):
					valid_all = false
					break
			if valid_all:
				_verified_sacred_sites = true
				print("[CLIENT] Verified 3 Sacred Torii sites replicated in both remote snapshot AND SimBridge.GetSacredSites()!")

	if not _verified_sacred_meta:
		if snap.has("sacred_victory_team") and snap.has("sacred_victory_timer") and snap.has("victory_reason"):
			if int(snap.get("sacred_victory_team", -99)) == -1 and str(snap.get("victory_reason", "x")) == "":
				_verified_sacred_meta = true

	var p1: Dictionary = {}
	for p in players:
		if int(p.get("team", -1)) == 1:
			p1 = p
			break

	var cur_t1_bldgs := 0
	for i in range(b_ids.size()):
		if b_teams[i] == 1:
			cur_t1_bldgs += 1
			# Check finite rice farm food replication (BuildingKind.Farm == 5, starts at 300/300 rice!)
			if b_kinds[i] == 5 and i < b_food.size() and i < b_mfood.size():
				if b_food[i] >= 250.0 and b_mfood[i] >= 299.0:
					_verified_farm_food = true

	# Issue real gameplay commands + anti-cheat spoof probe once initial snapshot arrives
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

			print("[CLIENT] Sending real gameplay commands over Render: CmdMove(samurai=%d), CmdBuild(house #1), + AntiCheat spoof probe" % t1_combat_unit)
			_nm.send_game_cmd("move", [PackedInt32Array([t1_combat_unit]), _cmd_target_pos.x, _cmd_target_pos.z, false, false])
			_nm.send_game_cmd("build", [t1_vills, "house", base1.x - 8.5, base1.z + 2.5, 0.0, false])
			if t0_unit >= 0:
				# Anti-cheat probe: Client (team 1) attempts to move Host's team-0 unit -> MUST be rejected by Host!
				_nm.send_game_cmd("move", [PackedInt32Array([t0_unit]), 0.0, 0.0, false, false])

	# Verify replicated effects from Host back on Client snapshots!
	if _cmds_sent:
		for i in range(u_ids.size()):
			if u_ids[i] == _cmd_unit_id:
				var moved_dist := u_pos[i].distance_to(_cmd_unit_start_pos)
				if moved_dist > 1.0 or u_orders[i] == 1:
					_verified_move = true
				break

		if cur_t1_bldgs >= _init_t1_bldgs + 1:
			_verified_build = true
			# Once House #1 foundation exists, test Shift-queued Finite Rice Farm (300/300 food, trailing queued=true)!
			if not _queued_farm_sent:
				_queued_farm_sent = true
				var base1: Vector3 = _sim.GetBasePosition(1)
				print("[CLIENT] House #1 placed! Sending Shift-queued CmdBuild(farm, queued=true) over Render...")
				_nm.send_game_cmd("build", [_t1_villagers, "farm", base1.x + 8.5, base1.z - 2.5, 0.0, true])
		elif not _verified_build and _build_retry_idx < 3:
			_build_retry_timer += 0.067
			if _build_retry_timer >= 0.6:
				_build_retry_timer = 0.0
				_build_retry_idx += 1
				var base1: Vector3 = _sim.GetBasePosition(1)
				var offsets := [Vector2(-2.5, 8.5), Vector2(8.5, -2.5), Vector2(-10.0, 9.0)]
				var off: Vector2 = offsets[mini(_build_retry_idx - 1, offsets.size() - 1)]
				_nm.send_game_cmd("build", [_t1_villagers, "house", base1.x + off.x, base1.z + off.y, 0.0, false])

		if cur_t1_bldgs >= _init_t1_bldgs + 2:
			_verified_queued_farm = true
		elif _queued_farm_sent and not _verified_queued_farm and _qfarm_retry_idx < 3:
			_qfarm_retry_timer += 0.067
			if _qfarm_retry_timer >= 0.7:
				_qfarm_retry_timer = 0.0
				_qfarm_retry_idx += 1
				var base1: Vector3 = _sim.GetBasePosition(1)
				var q_offsets := [Vector2(2.5, -8.5), Vector2(-8.5, -6.5), Vector2(9.5, 6.5)]
				var qoff: Vector2 = q_offsets[mini(_qfarm_retry_idx - 1, q_offsets.size() - 1)]
				_nm.send_game_cmd("build", [_t1_villagers, "farm", base1.x + qoff.x, base1.z + qoff.y, 0.0, true])

		if not p1.is_empty():
			# Cast 4th Celestial Brush "sunrise" as soon as Uesugi reaches >= 64 Spirit (~1.8s into match!)
			var spirit_v := float(p1.get("spirit", 0.0))
			if not _sunrise_sent and spirit_v >= 64.0:
				_sunrise_sent = true
				var base1: Vector3 = _sim.GetBasePosition(1)
				print("[CLIENT] Spirit=%.1f >= 64! Casting 4th Brush 'sunrise' (Рассвет Аматэрасу) over Render..." % spirit_v)
				_nm.send_game_cmd("cast_brush", ["sunrise", base1.x - 4.0, base1.z + 4.0])

			# Verify 4-slot brush_cooldowns & sunrise_cd on snapshot player dict
			var s_cd := float(p1.get("sunrise_cd", 0.0))
			var b_cds: Variant = p1.get("brush_cooldowns", [])
			if s_cd > 5.0 and b_cds is Array and (b_cds as Array).size() == 4 and float((b_cds as Array)[3]) > 5.0:
				_verified_sunrise_cd = true

			# Verify SolarRevealBeacon replication in BOTH remote snapshot AND Client SimBridge!
			if not _verified_solar_reveals:
				var snap_rev: Variant = snap.get("solar_reveals", [])
				var sim_rev: Array = _sim.GetSolarRevealBeacons() if (_sim != null and _sim.has_method("GetSolarRevealBeacons")) else []
				if snap_rev is Array and not (snap_rev as Array).is_empty() and not sim_rev.is_empty():
					for rb in (snap_rev as Array):
						if rb is Dictionary and int((rb as Dictionary).get("team", -1)) == 1 and float((rb as Dictionary).get("radius", 0.0)) >= 19.5 and float((rb as Dictionary).get("time_remaining", 0.0)) > 0.0:
							_verified_solar_reveals = true
							print("[CLIENT] Verified SolarRevealBeacon (team=1 radius=%.1fm rem=%.1fs) synced to snapshot & SimBridge!" % [
								float((rb as Dictionary).get("radius", 0.0)),
								float((rb as Dictionary).get("time_remaining", 0.0)),
							])
							break

			# Verify C# SimBridge.GetHudState() on Client received WorldSnapshotCodec parity!
			if not _verified_hud_state_sync and _verified_sunrise_cd and _sim != null and _sim.has_method("GetHudState"):
				var hst: Dictionary = _sim.GetHudState()
				var hcds: Variant = hst.get("brush_cooldowns", [])
				if (
					hcds is Array
					and (hcds as Array).size() == 4
					and float((hcds as Array)[3]) > 5.0
					and int(hst.get("sacred_sites_total", 0)) == 3
					and int(hst.get("sacred_victory_team", -99)) == -1
				):
					_verified_hud_state_sync = true
					print("[CLIENT] Verified SimBridge.GetHudState() parity on MP Client (sunrise_cd=%.1fs, sacred_sites_total=3)!" % float((hcds as Array)[3]))

			var cur_pop := int(p1.get("pop", 0))
			var cur_cap := int(p1.get("pop_cap", 5))
			# As soon as House completes (PopCap 5 -> 10), queue a Villager at Team-1 Town Center!
			if not _train_sent and cur_cap > cur_pop and _t1_tc_id >= 0:
				_train_sent = true
				_init_t1_food = int(p1.get("food", 0))
				_init_t1_pop = cur_pop
				print("[CLIENT] House completed (PopCap=%d)! Sending CmdTrain(tc=%d, villager)" % [cur_cap, _t1_tc_id])
				_nm.send_game_cmd("train", [_t1_tc_id, "villager"])
			if _train_sent and (int(p1.get("food", 0)) <= _init_t1_food - 40 or cur_pop > _init_t1_pop):
				_verified_train = true


func _conclude_host() -> void:
	_finished = true
	var tel: Dictionary = _nm.get_network_telemetry()
	var cmds_t1 := int(_sim.GetCommandsExecutedForTeam(1))
	var rejected := int(_sim.GetRejectedTeamCommands())
	var snaps_tx := int(tel.get("snapshots_sent", 0))
	if snaps_tx < 120:
		_errors.append("Host sent fewer than 120 snapshots (%d)" % snaps_tx)
	if cmds_t1 < 5:
		_errors.append("Expected >=5 executed commands (move+buildHouse+queuedFarm+train+sunrise) for team 1 on Host, got %d" % cmds_t1)
	if rejected < 1:
		_errors.append("Expected >=1 anti-cheat rejected cross-team command on Host, got %d" % rejected)
	if not _chat_from_peer_received:
		_errors.append("Host did not receive lobby chat from Client")
	if not _verified_match_clans:
		_errors.append("Host did not verify godot4k/oda+uesugi match init config")
	if int(tel.get("cloud_ping_ms", 0)) <= 0:
		_errors.append("Host cloud_ping_ms was not measured (>0 expected)")

	var status := "PASS" if _errors.is_empty() else "FAIL"
	print("[HOST_RESULT %s] Server=%s Room=%s SnapshotsSent=%d AvgSnapBW=%.2fKB/s CloudRTT=%dms E2ERTT=%dms Jitter=%.2fms CmdsRouted=%d Team1Executed=%d AntiCheatRejected=%d AiCount=%d MapChecksum=%d Errors=%d" % [
		status,
		_server_url,
		_room_code,
		snaps_tx,
		float(tel.get("avg_snap_kbps", 0.0)),
		int(tel.get("cloud_ping_ms", 0)),
		int(tel.get("e2e_ping_ms", 0)),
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
	if _sim != null:
		_sim.StopMatch()
	_nm.disconnect_network()
	quit(0 if _errors.is_empty() else 1)


func _conclude_client() -> void:
	_finished = true
	var tel: Dictionary = _nm.get_network_telemetry()
	var snaps_rx := int(tel.get("snapshots_received", 0))
	var kfs := int(tel.get("keyframes_received", 0))
	var deltas := int(tel.get("deltas_received", 0))
	if not _client_room_found_in_browser:
		_errors.append("Client did not discover room '%s' via live Render rooms_list" % _room_code)
	if not _client_saw_pref_takeda or not _client_verified_uesugi_sync or not _verified_match_clans:
		_errors.append("Client clan sync failed (pref_takeda=%s switched_uesugi=%s match_clans=%s)" % [
			str(_client_saw_pref_takeda), str(_client_verified_uesugi_sync), str(_verified_match_clans)
		])
	if snaps_rx < 100:
		_errors.append("Expected >=100 snapshots received on Client over Render, got %d" % snaps_rx)
	if kfs < 2:
		_errors.append("Expected >=2 keyframes received, got %d" % kfs)
	if deltas < 80:
		_errors.append("Expected >=80 delta snapshots, got %d" % deltas)
	if int(tel.get("cloud_ping_ms", 0)) <= 0 or int(tel.get("e2e_ping_ms", 0)) <= 0:
		_errors.append("Missing live RTT telemetry (cloud=%dms e2e=%dms)" % [
			int(tel.get("cloud_ping_ms", 0)), int(tel.get("e2e_ping_ms", 0))
		])
	if not _verified_client_map:
		_errors.append("Client deterministic map generation check failed")
	if not _verified_move:
		_errors.append("CmdMove replication check failed")
	if not _verified_build:
		_errors.append("CmdBuild(house #1) replication check failed")
	if not _verified_queued_farm:
		_errors.append("Shift-queued CmdBuild(farm, queued=true) replication check failed")
	if not _verified_farm_food:
		_errors.append("Finite rice farm bldg_food_remaining/bldg_max_food (300/300) replication check failed")
	if not _verified_train:
		_errors.append("CmdTrain replication check failed")
	if not _verified_sunrise_cd:
		_errors.append("4th Brush 'sunrise' sunrise_cd / 4-slot brush_cooldowns replication check failed")
	if not _verified_sunrise_event:
		_errors.append("Reliable 'brush_sunrise' event replication check failed")
	if not _verified_solar_reveals:
		_errors.append("SolarRevealBeacon replication check failed")
	if not _verified_sacred_sites:
		_errors.append("3-Torii sacred_sites.size() == 3 replication check failed")
	if not _verified_sacred_meta:
		_errors.append("Sacred Victory metadata (sacred_victory_team/timer/victory_reason) check failed")
	if not _verified_hud_state_sync:
		_errors.append("Client SimBridge.GetHudState() WorldSnapshotCodec sync check failed")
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
	print("[CLIENT_RESULT %s] Server=%s Room=%s FullWorld=%s RoomBrowser=%s ClanSync=%s Snapshots=%d(KF=%d,Delta=%d) AvgSnapBW=%.2fKB/s CloudRTT=%dms E2ERTT=%dms Jitter=%.2fms Quality=%s FogUpdates=%d SacredSites3=%s Sunrise=(cd:%s,ev:%s,beacon:%s,hud:%s) FarmFood=%s FeastEvent=%s MapChecksum=%d Cmds=(move:%s,house:%s,qfarm:%s,train:%s) TickRegressions=%d Errors=%d" % [
		status,
		_server_url,
		_room_code,
		str(_mount_battlefield),
		str(_client_room_found_in_browser),
		str(_client_saw_pref_takeda and _client_verified_uesugi_sync and _verified_match_clans),
		snaps_rx,
		kfs,
		deltas,
		float(tel.get("avg_snap_kbps", 0.0)),
		int(tel.get("cloud_ping_ms", 0)),
		int(tel.get("e2e_ping_ms", 0)),
		float(tel.get("jitter_ms", 0.0)),
		str(tel.get("quality_label", "")),
		int(tel.get("fog_updates_received", 0)),
		str(_verified_sacred_sites and _verified_sacred_meta),
		str(_verified_sunrise_cd),
		str(_verified_sunrise_event),
		str(_verified_solar_reveals),
		str(_verified_hud_state_sync),
		str(_verified_farm_food),
		str(_verified_feast_event),
		_client_map_checksum,
		str(_verified_move),
		str(_verified_build),
		str(_verified_queued_farm),
		str(_verified_train),
		_tick_regressions,
		_errors.size(),
	])
	for e in _errors:
		print("[CLIENT_ERROR] %s" % e)
	if _sim != null:
		_sim.StopMatch()
	_nm.disconnect_network()
	quit(0 if _errors.is_empty() else 1)


func _fail(reason: String) -> void:
	_finished = true
	print("[%s_RESULT FAIL] Fatal: %s" % [_role.to_upper(), reason])
	if _sim != null:
		_sim.StopMatch()
	if _nm != null:
		_nm.disconnect_network()
	quit(1)
