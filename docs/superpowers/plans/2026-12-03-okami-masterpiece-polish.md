# Ōkami Masterpiece Polish (Godot 4.7.2 .NET 4K) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:dispatching-parallel-agents` + `superpowers:test-driven-development` + `superpowers:verification-before-completion` to implement this plan across 4 conflict-free domain workstreams. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Port and elevate the 4 signature Ōkami Masterpiece systems — Interactive Sumi-e Celestial Brush Canvas Overlay, 4th Celestial Brush «Рассвет Аматэрасу · 日輪 (Sunrise)», 3-Torii 180s Sacred Victory («Божественное Вознесение»), and Economy/Ecology Parity (finite 300-rice fields + ~680–800 lush forest trees at 125 wood) — into `godot_remaster/` with full Render Cloud multiplayer parity and RTX 4060 visual verification.

**Architecture:** The authoritative C# simulation (`scripts/sim/`) owns Sunrise gameplay rules, `SolarRevealBeacon` fog reveals, 3 capturable `SacredSiteEntity` landmarks, 180s Sacred Victory countdown, finite farms, and abundant forest generation, replicating all new state via `SimBridge` binary snapshots and `NetworkManager.gd` over `wss://okami-age-of-shoguns.onrender.com/ws`. Presentation splits cleanly across three zero-overlap GDScript domains: 2D Sumi-e `CelestialBrushOverlay.gd` + 4-Brush/Torii HUD (`RtsHud.gd`, `MinimapView.gd`), 3D Sunrise VFX + Ascension Torii halos + `[V]` input (`VfxManager.gd`, `WorldController.gd`, `RtsCameraInput.gd`), and procedural Japanese audio (`SoundManager.gd`).

**Tech Stack:** Godot 4.7.2 .NET (`Forward+` Vulkan, C# .NET 8 + GDScript), Render Cloud `WebSocketPeer` (`wss://okami-age-of-shoguns.onrender.com/ws`), Inno Setup 6.

**Spec:** [OKAMI_SUPERPOWERS_MASTERPIECE_HANDOFF.md](file:///c:/Users/tagir/OneDrive/Desktop/AOE-like%20strategy%20game/godot_remaster/docs/OKAMI_SUPERPOWERS_MASTERPIECE_HANDOFF.md)

## Global Constraints

- Godot 4.7.2 .NET console: `C:\Tools\Godot_4.7.2_mono\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`.
- Never modify `game/` or `tools/asset_pipeline/` in parent `AGEOFEMPIRES` repo.
- Hotkey for 4th Celestial Brush **Sunrise** MUST be **`V`** (plus optional **`8`**) — NEVER `R` (`R` stays strictly bound to 45° wall/gate rotation).
- Zero color emojis in HUD/UI (use painted woodblock PNGs or crisp vector/procedural icons).
- `CelestialBrushOverlay` MUST set `MOUSE_FILTER_IGNORE` on every overlay Control so clicks always pass through to the 3D battlefield.
- All new C# gameplay rules MUST be developed via TDD (`RED -> GREEN -> REFACTOR`) with automated assertions passing alongside all 7 existing soak suites, `0` warnings and `0` errors in `ExportRelease`.
- Live Render multiplayer (`wss://okami-age-of-shoguns.onrender.com/ws`) MUST stay 100% compatible with zero server edits (`HOST PASS` + `CLIENT PASS`).

## Review Focus

1. **Hotkey `R` Regression:** Pressing `R` while placing walls/gates MUST still rotate by 45° and MUST NEVER arm Sunrise (`V` arms Sunrise).
2. **Sacred Victory Edge Cases:** Training mode (`GameMode.Training`) or single-team matches MUST NEVER start the 180s Sacred Victory countdown; contesting or losing even 1 of the 3 Torii sites MUST immediately reset `SacredVictoryTeam = -1`, `SacredVictoryTimer = 0`, and emit `sacred_victory_broken`; defeated teams' lingering units cannot hold a site.
3. **Sunrise Brush Fog, Stealth & Training Cooldown:** Casting Sunrise in Skirmish deducts `75` Spirit (modified by clan `BrushCostMultiplier`), sets `40s` CD (`1.5s` free in Training), reveals `20m` Fog of War for `14s` via `SolarRevealBeacon`, heals allied non-garrisoned units `+35 HP` with `10s` `SolarBuffTimer`, strips hostile Shinobi `StealthTimer = 0`, and deals `45` Spirit damage ONLY to hostile Demons/Yokai/Shinobi within `16m` (not ordinary hostile samurai/villagers).
4. **Finite Rice Field Depletion:** A farm starts with `300` rice (`500` for neutral peasant farms), scales up with Farm/Mill techs (`+75 / +125 / +175 / +250`), cleanly removes itself when `FoodRemaining <= 0` without throwing exceptions or leaving villagers stuck, and auto-reassigns villagers to another farm/food source.
5. **Multiplayer Snapshot & Overlay Non-Blocking Safety:** Clients joining over `wss://okami-age-of-shoguns.onrender.com/ws` MUST receive 4-slot `BrushCooldowns`, `SacredSites`, `SacredVictoryTeam`, `SacredVictoryTimer`, `VictoryReason`, and `SolarRevealBeacons` cleanly without deserialization length mismatch; `CelestialBrushOverlay` MUST never intercept pointer clicks or break selection/casting.

---

### Task 1: C# Simulation — Sunrise Brush, 3-Torii Sacred Victory, Finite Rice Fields & Abundant Forests (TDD)

**Owner:** `34b33cb4-9570-401a-9ca6-383e4af1d24e` (`godot-sim-engineer`)

**Files:**
- Modify: `godot_remaster/scripts/sim/GameTypes.cs`
- Modify: `godot_remaster/scripts/sim/GameData.cs`
- Modify: `godot_remaster/scripts/sim/FogOfWar.cs`
- Modify: `godot_remaster/scripts/sim/MapGenerator.cs`
- Modify: `godot_remaster/scripts/sim/RtsSimulation.cs`
- Modify: `godot_remaster/scripts/sim/RtsSimulation.Combat.cs`
- Modify: `godot_remaster/scripts/sim/RtsSimulation.HeroesKarmaQuests.cs`
- Modify: `godot_remaster/scripts/sim/SimBridge.cs`
- Test: `godot_remaster/tests/OkamiMasterpieceTests/` (or extended console harness in `scratch/FreezeAndVillageSoak/Program.cs`)

**Interfaces:**
- Produces:
  - `BrushPowerId.Sunrise = 3`, `EnumCodec.TryParseBrush("sunrise", out id)`, `GameData.GetBrush(BrushPowerId.Sunrise)` (`SpiritCost = 75`, `Cooldown = 40`, `Radius = 16`, `Kanji = "日輪"`, `Name = "Рассвет Аматэрасу"`).
  - `PlayerState.BrushCooldowns` length `4`, `UnitEntity.SolarBuffTimer`, `SolarRevealBeacon { Id, Team, X, Z, Radius, TimeRemaining }`.
  - `SacredSiteEntity { Id, X, Z, Name, OwnerTeam, CapturingTeam, Progress, Contested, Radius }`, `RtsSimulation.SacredSites`, `RtsSimulation.SolarReveals`, `RtsSimulation.SacredVictoryTeam` (`int`, `-1` if none), `RtsSimulation.SacredVictoryTimer` (`float`), `RtsSimulation.VictoryReason` (`"conquest"` | `"sacred"` | `""`).
  - `SimEventType`: `BrushSunrise` (`"brush_sunrise"`), `SacredSiteCaptured` (`"sacred_site_captured"`), `SacredVictoryStarted` (`"sacred_victory_started"`), `SacredVictoryBroken` (`"sacred_victory_broken"`).
  - `SimBridge` GDScript-callable API:
    - `GetSacredSites() -> GArray` (each dict: `id, x, z, y, name, owner_team, capturing_team, progress, contested, radius`)
    - `GetSolarRevealBeacons() -> GArray` (each dict: `id, team, x, z, radius, time_remaining`)
    - `GetHudState() -> GDict` adds: `brush_cooldowns` (4 floats), `sacred_victory_team` (`int`), `sacred_victory_timer` (`float`), `victory_reason` (`String`), `sacred_sites_owned` (`int`), `sacred_sites_total` (`int`).
    - `SerializeWorldSnapshot` / `ApplyWorldSnapshot` replicates 4 brush cooldowns, `SacredSites`, `SacredVictoryTeam`, `SacredVictoryTimer`, `VictoryReason`, and `SolarReveals`.

- [ ] **Step 1 (RED): Write failing TDD tests for all 5 Review Focus areas**
  - Test 1 (`SunriseBrush`): casts `BrushPowerId.Sunrise` -> asserts `Spirit` drops by `75`, CD = `40s` (`1.5s` in Training), `SolarRevealBeacon` spawned (`Radius=20`, `TimeRemaining=14`), `Fog.IsVisible(team, cx, cz)` becomes `true`, allied wounded unit heals `+35 HP` & gets `SolarBuffTimer >= 9.9f`, hostile stealthed Shinobi has `StealthTimer == 0` & takes `45` Spirit damage, hostile Oni takes `45` Spirit damage, ordinary hostile Ashigaru takes `0` damage, and `BrushSunrise` event emitted.
  - Test 2 (`SacredVictoryAscension`): spawns Skirmish (`>= 2` teams) -> asserts `SacredSites.Count == 3`, each `>= 22m` apart & `>= 26m` from bases; military units capture all 3 uncontested -> asserts `SacredVictoryTeam == 0`, `SacredVictoryTimer == 180f`, `SacredVictoryStarted` emitted, `+1.5 gold/s` & `+0.6 spirit/s` trickle; enemy contests 1 site -> asserts `SacredVictoryTeam == -1`, `SacredVictoryTimer == 0f`, `SacredVictoryBroken` emitted; re-securing and advancing `180s` triggers `Winner == 0`, `VictoryReason == "sacred"`; Training mode NEVER starts countdown.
  - Test 3 (`FiniteRiceFields`): asserts player Farm `FoodRemaining == 300f`, neutral peasant farm `500f`, researching Farm/Mill techs adds `+75/+125/+175/+250` (Era IV total `925f`), harvesting to `0` removes the farm cleanly and reassigns villager without crashing.
  - Test 4 (`AbundantForests`): generates 3 seeds -> asserts tree count in `[620, 880]` and every tree `Amount == 125f` with `0` base/building overlaps.
  - Test 5 (`SnapshotParity`): serializes & applies keyframe + delta snapshots across `SimBridge` -> asserts Client sees exact 4 `BrushCooldowns`, `SacredSites`, `SacredVictoryTeam`, `SacredVictoryTimer`, `VictoryReason`, and `SolarReveals`.
- [ ] **Step 2: Run TDD tests and verify RED failure** (confirm tests fail for missing features, not syntax typos).
- [ ] **Step 3 (GREEN): Implement minimal clean C# production code** across `GameTypes.cs`, `GameData.cs`, `FogOfWar.cs`, `MapGenerator.cs`, `RtsSimulation*.cs`, `SimBridge.cs`.
- [ ] **Step 4: Run full TDD suite + existing 7 soak suites + `dotnet build -c ExportRelease --no-incremental`** -> verify ALL PASS, `0` warnings, `0` errors.

---

### Task 2: 3D Sunrise VFX, 3-Torii Ascension Halos & `[V]` Hotkey Wiring

**Owner:** `34996e3a-3bae-43cc-9075-14ecb1779d2a` (`godot-world-vfx-ui-engineer`)

**Files:**
- Modify: `godot_remaster/vfx/VfxManager.gd`
- Modify: `godot_remaster/scripts/render/WorldController.gd`
- Modify: `godot_remaster/scripts/render/RtsCameraInput.gd`

**Interfaces:**
- Consumes:
  - `SimBridge.GetSacredSites()`, `SimBridge.GetSolarRevealBeacons()`, `GetHudState()` (`sacred_victory_team`, `sacred_victory_timer`), `SimEventType` `"brush_sunrise"`, `"sacred_site_captured"`, `"sacred_victory_started"`, `"sacred_victory_broken"`.
  - `CelestialBrushOverlay` methods (Task 3): `set_active_power(power: String)`, `trigger_cast_stamp(power: String, screen_pos: Vector2)`.
  - `SoundManager` methods (Task 4 audio): `play_brush_arm()`.
- Produces:
  - `VfxManager.spawn_brush_sunrise(pos: Vector3)` + `"brush_sunrise"` & `"sacred_victory_started"` event dispatch.
  - `WorldController.sync_sacred_sites()` rendering 3 capturable Sacred Torii landmarks with capture progress ring, contested crimson pulse, and blazing golden Ascension halo/pillar when `sacred_victory_team >= 0`; instantiates `CelestialBrushOverlay` on canvas layer and connects to `RtsCameraInput` & `RtsHud`.
  - `RtsCameraInput`: hotkey `KEY_V` (and `KEY_8`) arms `"sunrise"` brush (preserving `KEY_R` strictly for 45° building rotation!), triggers `CelestialBrushOverlay.set_active_power(...)` & `SoundManager.play_brush_arm()`, and triggers `CelestialBrushOverlay.trigger_cast_stamp(power, mouse_pos)` on cast click; adds QA CLI flags `--qa-brush-arm=sunrise`, `--qa-brush-cast=sunrise`, `--qa-sacred-ascension`.

- [ ] **Step 1:** Implement `spawn_brush_sunrise` in `VfxManager.gd` (triple concentric ground rings `16.5m / 11.5m / 6.5m`, golden sunburst beams, rising solar flare embers, sakura petals, fluttering Ofuda talismans, 6 white-crimson origami cranes, `日輪!!` manga popup) + persistent `SolarRevealBeacon` golden ground aura.
- [ ] **Step 2:** Wire 3 Sacred Torii capture sites & golden Ascension halos/pillars in `WorldController.gd` + mount `CelestialBrushOverlay` cleanly with null-safe guard.
- [ ] **Step 3:** Wire hotkey `V` (`8`) for `"sunrise"` in `RtsCameraInput.gd` (verifying `R` stays wall/gate rotate!) + brush arm/disarm/stamp notifications to `CelestialBrushOverlay` and `SoundManager.play_brush_arm()`.
- [ ] **Step 4:** Run Godot `--check-only` on all 3 scripts (`0` warnings, `0` errors) and capture RTX 4060 QA screenshots of Sunrise VFX + 3-Torii Ascension.

---

### Task 3: Interactive Sumi-e `CelestialBrushOverlay.gd`, 4-Brush HUD, Sacred Torii Top Bar & Finite Farm UI

**Owner:** `e2f61a48-70c2-4e52-b377-b5d80b6b556e` (`Japanese Ukiyo-e UI & Main Menu Artist`)

**Files:**
- Create: `godot_remaster/scripts/ui/CelestialBrushOverlay.gd`
- Modify: `godot_remaster/scripts/ui/RtsHud.gd`
- Modify: `godot_remaster/scripts/ui/MinimapView.gd`

**Interfaces:**
- Consumes:
  - `SimBridge.GetHudState()` (`brush_cooldowns` [4], `sacred_victory_team`, `sacred_victory_timer`, `victory_reason`, `sacred_sites_owned`, `sacred_sites_total`), `SimBridge.GetSacredSites()`.
- Produces:
  - `class_name CelestialBrushOverlay extends CanvasLayer` (`layer = 45`, every Control `MOUSE_FILTER_IGNORE`):
    - `set_active_power(power: String) -> void` (`""`, `"bloom"`, `"thunder"`, `"gale"`, `"sunrise"`)
    - `trigger_cast_stamp(power: String, screen_pos: Vector2) -> void`
  - `RtsHud.gd`: 4th Celestial Brush medallion **`Рассвет [V]`** (custom painted/vector sun-disc icon `#ffb838`, `75 Духа`, zero emojis), Top-Bar **Sacred Torii Counter Pill** (`Тории 0/3` -> pulsing `Тории 3/3 · 2:59` clickable to focus camera on first Sacred Torii + tactical alert toast), Victory Overlay Sacred subtitle (*«Божественное Вознесение — все 3 Священных Тории под защитой Ками!»*), and finite farm remaining rice readout (`Рис: 300/300`, never `∞`).
  - `MinimapView.gd`: renders 3 Sacred Torii markers with neutral/team colors and golden Ascension pulse.

- [ ] **Step 1:** Create `scripts/ui/CelestialBrushOverlay.gd`: warm gilded washi-parchment edge vignette (`MOUSE_FILTER_IGNORE`), breathing Kanji watermark (`桜 / 雷 / 風 / 陽`), live tapered dry-brush sumi-e ink strokes + celestial glow + ink droplets fading over `0.45s`, and cast hanko stamp (`桜花!!`, `迅雷!!`, `疾風!!`, `日輪!!`) + glowing Ensō circle burst (`0.52s` Ensō + `0.85s` stamp).
- [ ] **Step 2:** Upgrade `RtsHud.gd` bottom-right Celestial Brush panel to 4 balanced Ensō medallions (`Цветение`, `Гроза`, `Вихрь`, `Рассвет [V]`), add Top-Bar Sacred Torii counter & Ascension countdown pill, Sacred Victory subtitle, and finite farm remaining-rice display.
- [ ] **Step 3:** Draw 3 Sacred Torii site markers in `MinimapView.gd`.
- [ ] **Step 4:** Run Godot `--check-only` on all 3 scripts (`0` warnings, `0` errors) and capture RTX 4060 screenshots showing armed Sunrise Sumi-e Brush Canvas Overlay + 4-Brush HUD + Top-Bar `Тории 3/3 · 2:59` Ascension timer!

---

### Task 4: Procedural Japanese Audio (`SoundManager.gd`) & Render Cloud Netcode Parity (`NetworkManager.gd`)

**Owners:**
- **4A (Audio):** `d2cdd17e-7584-4f05-b882-3c4214a97b8d` (`Japanese BGM & Foley Audio Engineer`)
  - Files: `godot_remaster/scripts/render/SoundManager.gd`, `godot_remaster/assets/audio/sfx_brush_arm.wav`, `godot_remaster/assets/audio/sfx_brush_sunrise.wav`, `godot_remaster/assets/audio/sfx_horagai_ascension.wav`
  - Synthesize 3 warm acoustic Japanese WAVs (zero clipping, Master Limiter safe) and wire `play_brush_arm()`, `"brush_sunrise"`, `"sacred_victory_started"`, `"sacred_victory_broken"`, `"sacred_site_captured"` in `SoundManager.gd`. Verify `--check-only` EXIT=0.
- **4B (Render Netcode):** `4295379e-8dc6-48cf-b513-6a165d7f720b` (`godot-net-engineer`)
  - Files: `godot_remaster/scripts/net/NetworkManager.gd`, `godot_remaster/tests/mp_soak_test.gd`
  - Verify & update `NetworkManager.gd` so `"sunrise"` brush casts (`cast_brush` with `"sunrise"`), 4-slot brush cooldowns, `SacredSites`, `SacredVictoryTeam`, `SacredVictoryTimer`, `VictoryReason`, `SolarRevealBeacons`, and `"brush_sunrise"` / `"sacred_victory_*"` events sync cleanly over `wss://okami-age-of-shoguns.onrender.com/ws`. Add a `"sunrise"` cast + `SacredSites` sync check to `tests/mp_soak_test.gd` and run live 2-process Render test (`HOST PASS` + `CLIENT PASS`).

---

### Task 5: Code Review, Full Verification Gate, Release Export, Installer & Git Commit

- [ ] Run fresh `dotnet build -c ExportRelease --no-incremental` (`0` warnings, `0` errors) + full C# TDD & 7 soak suites.
- [ ] Run live 2-process Render Cloud soak test (`wss://okami-age-of-shoguns.onrender.com/ws`) -> confirm `HOST PASS`, `CLIENT PASS`, `0` errors.
- [ ] Capture and visually inspect fresh RTX 4060 screenshots of:
  1. Armed Sumi-e Celestial Brush Canvas Overlay (`陽` watermark + tapered ink strokes + 4-Brush HUD with `Рассвет [V]`).
  2. Sunrise `日輪!!` 3D VFX burst + golden rings/cranes + cast stamp.
  3. 3-Torii Sacred Ascension countdown (`Тории 3/3 · 2:59` + blazing golden Torii halos + lush abundant forests + finite farm display).
- [ ] Export standalone `KamisOfSengoku_4K.exe`, run standalone smoke test (`ExitCode=0`), recompile `KamiNoKuni_4K_Setup.exe`, update Desktop installer + shortcut, commit cleanly in `godot_remaster/`.
