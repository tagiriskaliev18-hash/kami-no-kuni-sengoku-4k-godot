# Live Render.com Multiplayer Server Spec (For Godot 4.7.2 Client Integration)

**Status:** LIVE & DEPLOYED (auto-deploys from `origin/main` via `render.yaml`)  
**Target:** Use this existing cloud relay server directly from the Godot application (`WebSocketPeer`) so players can host rooms and join each other across the internet (Moscow, Czechia, Serbia, etc.) by Room Code — **zero port forwarding, zero VPN, zero second server needed!**

---

## 1. Live Production Endpoints

| Parameter | Value |
|---|---|
| **HTTPS Origin** | `https://okami-age-of-shoguns.onrender.com` |
| **WebSocket URL (TLS)** | `wss://okami-age-of-shoguns.onrender.com/ws` |
| **Region & Plan** | Render.com `frankfurt`, `plan: starter` (always-on, Node 22) |
| **Server Source** | `game/server/mp-server.mjs` (started via `render.yaml`) |
| **Healthcheck** | `GET https://okami-age-of-shoguns.onrender.com/healthz` |
| **Open Rooms List** | `GET https://okami-age-of-shoguns.onrender.com/api/rooms` |
| **Server Mode Probe** | `GET https://okami-age-of-shoguns.onrender.com/api/mp/mode` → `{"ok":true,"mode":"cloud","wsPath":"/ws"}` |

> **Important boundary:** The browser version also uses this exact Render server (`game/server/mp-server.mjs`). **No server changes are required** for Godot-to-Godot multiplayer — the server is an engine-agnostic RFC-6455 JSON text WebSocket room relay!

---

## 2. Exact WebSocket Relay Protocol (`wss://okami-age-of-shoguns.onrender.com/ws`)

All messages are **UTF-8 JSON Text Frames** (RFC-6455 opcode `0x01`, max payload `1 MB`). Server sends WebSocket Ping frames every 20s (handled automatically by Godot's `WebSocketPeer.poll()`).

### A. Room Creation & Joining (Lobby)

1. **Host opens a room (`Client → Server`):**
   ```json
   {
     "type": "host_open",
     "name": "PlayerName",
     "playerCount": 2,
     "startingAge": 1,
     "civ": "oda",
     "roomCode": "GD4821",
     "disabledAiTeams": []
   }
   ```
   - `roomCode` is optional (if omitted or taken, server auto-generates e.g. `HIKARI54`). Using a prefix like `GD` (e.g. `GD` + 4 digits) cleanly distinguishes Godot rooms in `/api/rooms` while keeping codes short to share!
   - **Server replies:**
     - `welcome`: `{"type":"welcome","team":0,"isHost":true,"roomCode":"GD4821","reconnectToken":"<hex>","lobby":{...}}`
     - `lobby_state`: `{"type":"lobby_state","lobby":{"roomCode":"...","playerCount":2,"startingAge":1,"started":false,"slots":[...]}}`

2. **Friend joins by Room Code (`Client → Server`):**
   ```json
   {
     "type": "join",
     "name": "FriendName",
     "roomCode": "GD4821"
   }
   ```
   - **Server replies:**
     - `welcome`: `{"type":"welcome","team":1,"isHost":false,"roomCode":"GD4821","reconnectToken":"<hex>","lobby":{...}}`
     - `lobby_state` + system `chat` broadcast to the room.
   - On error (wrong code / match already started / room full): `{"type":"error","message":"..."}`.

3. **Auto-Reconnect (25-second grace window):**
   ```json
   {
     "type": "rejoin",
     "roomCode": "GD4821",
     "reconnectToken": "<saved_token>",
     "name": "PlayerName"
   }
   ```
   - Broadcasts `peer_reconnecting` on drop and `peer_rejoined` on success.

4. **Lobby Controls:**
   - `{"type":"list_rooms"}` → `{"type":"rooms_list","rooms":[...]}`
   - `{"type":"set_civ","team":0,"civ":"takeda"}`
   - `{"type":"set_slot_ai","team":1,"enabled":true}` (Host only)
   - `{"type":"remove_all_ai","enabled":false}` (Host only)
   - `{"type":"set_config","playerCount":4,"startingAge":1}` (Host only)
   - `{"type":"chat","text":"Ready!"}` → broadcasts `{"type":"chat","sender":"...","text":"..."}`

5. **Start Match (Host → All Peers):**
   ```json
   {
     "type": "start_match",
     "config": {
       "engine": "godot",
       "seed": 123456,
       "playerCount": 2,
       "startingAge": 1,
       "slots": []
     }
   }
   ```
   - Server marks `room.lobby.started = true` and broadcasts `{"type":"start_match","config":...,"lobby":...}` to **every peer in the room** (including Host).
   - `config` is relayed **as-is** — Godot can place its own deterministic map seed, civs, and settings inside `config`!

---

## 3. In-Match Relay (Authoritative Host + Low-Latency Clients)

1. **Client → Host Command (`net_cmd`):**
   - Client sends: `{"type":"net_cmd","cmd":{"kind":"move","unitIds":[1,2],"x":12.5,"z":-4.0}}`
   - Server attaches authenticated `team: peer.team` and forwards ONLY to Host:
     `{"type":"net_cmd","team":1,"cmd":{...}}`
   - `cmd` is completely opaque to the server — Godot can send any Godot RTS command payload!

2. **Host → Specific Client Feedback (`cmd_feedback`):**
   - Host sends: `{"type":"cmd_feedback","targetTeam":1,"ok":false,"reason":"Not enough wood"}`
   - Server relays ONLY to peer with `team == targetTeam`.

3. **Host → All Clients State Broadcast (`state_sync` — Zero-Parse Fast Path!):**
   - Host sends UTF-8 JSON string starting **literally** with `{"type":"state_sync",`:
     ```json
     {"type":"state_sync","state":{"isDelta":true,"tick":120,"units":[...]}}
     ```
   - **Zero-Parse Optimization:** `mp-server.mjs` detects the literal prefix `{"type":"state_sync"` and relays the raw WebSocket frame directly to all non-host peers **without `JSON.parse` or `JSON.stringify`** (~1.5 ms server overhead!).
   - **Backpressure & Coalescing:**
     - Limit is `16 KB` per peer socket with **latest-only coalescing** for normal deltas (prevents TCP bufferbloat!).
     - Frames whose first 160 bytes contain `"isDelta":false`, `"full":true`, `"removedUnitIds"`, `"removedBuildingIds"`, or `"removedAnimalIds"` are treated as **reliable keyframes / structural updates** and are NEVER coalesced/dropped!
   - **Bandwidth Recommendation (proven in Browser MP):**
     - Send at **12–15 Hz** (`65–80 ms` interval) using compact numeric arrays/tuples for moving units (`[id, x, y, z, vx, vz, rot, hp, animIdx]`) and only send keyframes on start / rejoin / `request_keyframe` / every ~20–30s (WebSocket is reliable TCP!). Keep delta packets `< 5 KB`.

4. **Keyframe Request (`request_keyframe`):**
   - Client sends `{"type":"request_keyframe"}` → server forwards `{"type":"request_keyframe","team":1}` to Host.

5. **Ping & True End-to-End Host↔Client Ping:**
   - **Server ping:** Client sends `{"type":"net_ping","t":<ms>}` → server immediately echoes `{"type":"net_pong","t":<ms>}`.
   - **True E2E ping (Client ↔ Server ↔ Host):**
     - Client sends `{"type":"e2e_ping","t":<ms>}` → Host receives `{"type":"e2e_ping","fromTeam":1,"t":<ms>}` → Host replies `{"type":"e2e_pong","toTeam":1,"t":<ms>}` → Client receives `{"type":"e2e_pong","t":<ms>}`.
   - **Optional RTT report:** Client sends `{"type":"client_rtt","rtt":85}` → forwarded to Host.

---

## 4. Critical Godot 4 `WebSocketPeer` Implementation Notes

1. **Buffer Sizes (CRITICAL!):** Set BEFORE `connect_to_url()`:
   ```gdscript
   var ws := WebSocketPeer.new()
   ws.inbound_buffer_size = 1024 * 1024   # 1 MB (matches server MAX_WS_PAYLOAD)
   ws.outbound_buffer_size = 1024 * 1024  # 1 MB
   var err := ws.connect_to_url("wss://okami-age-of-shoguns.onrender.com/ws")
   ```
   *(Default Godot 64 KB buffer can drop larger keyframes!)*
2. **Preserve Zero-Parse Prefix:** GDScript `JSON.stringify(dict)` does not guarantee `"type"` is serialized first. For `state_sync`, construct the outer envelope explicitly:
   ```gdscript
   var payload := '{"type":"state_sync","state":' + JSON.stringify(state_dict) + '}'
   ws.send_text(payload)
   ```
   And place `"isDelta":false` near the front of `state_dict` (or manually build `'{"isDelta":false,...'`) for keyframes so the server's 160-byte header scan recognizes them immediately!
3. **Also support local fallback:** Default the Godot Multiplayer server URL field to `wss://okami-age-of-shoguns.onrender.com/ws` (Cloud Render), while still allowing `ws://127.0.0.1:7777/ws` or LAN IP for offline local testing.
4. **Also keep `godot_remaster` completely decoupled from `game/server/mp-server.mjs`:** Do not change existing browser message formats on `mp-server.mjs`; everything Godot needs is already live and tested on `wss://okami-age-of-shoguns.onrender.com/ws`!
