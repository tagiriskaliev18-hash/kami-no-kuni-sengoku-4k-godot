# Kami no Kuni: Sengoku 4K — Quests, Neutral Enterprises, Stuck-Free AI, Universal Selection, Wolves & Animation Overhaul Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restore the complete Samurai+Wife and Edoia/Goddess Sunmo quests with Gift of Sunmo ability, fix multiplayer per-player quest dialog isolation with stealthy map quest hints, expand map trees/gold with 6 neutral peaceful enterprises (sawmills, gold mines, pastures), eliminate villager pathfinding/texture stuck bugs, implement universal hover/click inspection & cursor feedback for every map object, sculpt larger fiercer wolves, and audit/fix all 3D animations.

**Architecture:** Clean 2-wave parallel execution with strict interface contracts between C# simulation (`scripts/sim/`), Blender 5.3 GLB assets (`assets/raw_glb/`), Godot 4.7 rendering/input/network (`scripts/render/`, `scripts/net/`, `scripts/ui/MinimapView.gd`), and Ukiyo-e HUD (`scripts/ui/RtsHud.gd`). All simulation rules are verified via headless .NET TDD tests (`tests/OkamiMasterpieceTests/`) before visual/live Vulkan RTX 4060 verification and release export.

**Tech Stack:** Godot 4.7.2 .NET (Forward+ Vulkan), C# .NET 9, GDScript, Blender 5.3 CLI Python, WebSocket/ENet Multiplayer (`NetworkManager.gd`).

## Global Constraints
- C# build (`dotnet build KamisOfSengoku.csproj -c ExportRelease`): **0 errors, 0 warnings**.
- All TDD suites (`H1..H11` in `tests/OkamiMasterpieceTests`) must pass 100%.
- Never break gameplay mesh/bone contracts (`Shiro_Rider*`/`Kansai_Dragon*`, `ForearmL`/`Head`/`Jaw`, `SolarHalo`/`OrbRing`, `Jorogumo_*`, `GateDoor_L/R`, `Era1..4_Gear`/`ricehat`/`Tool_*`).
- Always back up any GLB or binary before overwriting.
- Keep `AGEOFEMPIRES/` reference repository strictly read-only.
- Multiplayer dialog state MUST be strictly per-team (`_teamDialogs[0..4]`) so no player can trigger or dismiss another player's quest dialog.
- Preserve Okami / Sumi-e ink outlines (`hero_hull_outline.gdshader` + `sobel_ink_post.gdshader`) across all reimported assets.

## Shared Interface Contract (C# SimBridge ↔ GDScript)
- **Enums:**
  - `NatureKind.Wolf = 14` (hostile timber/dire wolf; `animal_wolf.glb`).
  - `EnterpriseKind : byte { Sawmill = 0, GoldMine = 1, Pasture = 2 }`.
  - `SimCommandKind`: add `DismissDialog`, `AcceptQuest`, `GatherEnterprise`.
- **SimBridge Commands:**
  - `CmdDismissDialogForTeam(int team, int dialogId = -1)` / `CmdDismissDialog(int dialogId = -1)`
  - `CmdAcceptQuestForTeam(int team, int questId)` / `CmdAcceptQuest(int questId)`
  - `CmdGatherEnterpriseForTeam(int team, int[] unitIds, int enterpriseId, bool queued = false)` / `CmdGatherEnterprise(...)`
- **Snapshot Dictionary Keys (`PollSnapshotInternal(viewerTeam)` & `NetworkManager.gd`):**
  - `team_dialogs`: `Dictionary` keyed `"0".."4"`, each entry `{ "id": int, "team": int, "speaker": String, "title": String, "text": String, "quest_kind": String, "target_x": float, "target_z": float, "has_target": bool, "quest_id": int, "accept_label": String, "decline_label": String, "can_accept": bool }`
  - `dialog_id`, `dialog_owner_team`, `dialog_speaker`, `dialog_title`, `dialog_text`, `dialog_quest_kind`, `dialog_target_x`, `dialog_target_z`, `dialog_has_target`, `dialog_quest_id`, `dialog_accept_label`, `dialog_decline_label`, `dialog_can_accept` (populated for `viewerTeam >= 0 ? viewerTeam : _localTeam`)
  - `enterprises`: `Array` of `{ "id": int, "kind": int, "name": String, "x": float, "z": float, "building_id": int, "status": int, "allied_team": int, "resource_remaining": float, "max_resource": float, "task_kind": String, "req_wood": int, "req_food": int, "req_stone": int, "req_gold": int, "threats_alive": int, "threat_x": float, "threat_z": float, "desc": String }`
    - `status`: `0 = Available`, `1 = Active (Hunting Threats)`, `2 = Completed (Allied & Gatherable)`, `3 = Failed`
  - `quest_hints`: `Array` of `{ "id": String, "kind": String, "x": float, "z": float, "active": bool, "completed": bool }` (stealthy map/minimap whisper coordinates — never leaks FoW!)
  - `bldg_enterprise_ids`: `int[]` aligned with `bldg_ids` (`-1` for normal buildings, `enterprise.Id` for enterprise main/helper buildings).

---

## Wave 1 Tasks (Parallel)
- [ ] **Task 1 (C# Sim Architect):** Quests (Samurai+Wife, Edoia+Sunmo Gift), Per-Team Dialogs & MP Isolation, 6 Neutral Peaceful Enterprises, Richer Trees/Gold + Wild Fierce Wolves, Stuck-Free Villager AI, and TDD Suites `H6..H11`.
- [ ] **Task 2 (Blender 3D & Anim Master):** Full keyframe animation audit across all 35 animated GLBs, sculpt larger & fiercer `animal_wolf.glb` and enhanced `animal_amaterasu_wolf.glb` (with crisp `Attack` clip!), fix any broken unit clips (e.g. `unit_ozutsu` 0.17s Idle, `unit_villager` Forage/Butcher upright pose), and headless reimport into Godot prefabs with Okami outlines intact.

## Wave 2 Tasks (Parallel, after Wave 1 verified)
- [ ] **Task 3 (Godot Render, Input, Minimap & Network Engineer):** Universal 6-class entity picking & hover/selection 3D highlights (every individual tree, gold, stone, berry, animal, enterprise, treasure, Torii, building, unit), visual gather-order targeting & cursor context signal, wolf prefab binding + animation state polish, subtle stealthy minimap quest whispers, and `NetworkManager.gd` per-team dialog/enterprise/quest sync.
- [ ] **Task 4 (Godot Ukiyo-e HUD & UX Artist):** Universal Object Inspector Card for every clickable map object, interactive per-team Washi Quest Scroll panel (Accept/Help/Focus/Close scoped strictly to `local_team`), prominent Goddess Sunmo ability button `[U]` + global ceasefire banner, contextual hover cursor tooltip pill, and tasteful UI polish.

## Wave 3 (Verification & Release)
- [ ] **Task 5 (Final Verification, Release Export & Desktop Shortcut):** Full C# ExportRelease build, `OkamiMasterpieceTests` (H1..H11), GDScript `--check-only`, live Vulkan RTX 4060 visual critic capture (menu, wolves, dense forest + tree hover/selection, neutral enterprise, Samurai & Sunmo quests, villager gathering), Windows Release `.exe` export, live `.exe` smoke test, and Desktop shortcut creation (`C:\Users\user\Desktop\Kami no Kuni — Sengoku 4K (Godot).lnk`).
