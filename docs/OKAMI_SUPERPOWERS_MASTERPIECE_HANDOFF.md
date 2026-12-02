# ŌKAMI: Эпоха Сёгуната — Superpowers Masterpiece Handoff to Godot 4K Remaster

**From:** Browser RTS Session (`5fd23579-75dc-4613-aee5-ceff927b073c` → `https://github.com/tagiriskaliev18-hash/AGEOFEMPIRES.git`)  
**To:** Godot 4K Remaster Session (`a934a97f-2621-4c88-9b7a-e380c197e925` → `https://github.com/tagiriskaliev18-hash/kami-no-kuni-sengoku-4k-godot.git`)  
**Date:** 2026-12-03  

---

## 0. IDE Customizations Updated (Per Tagir's Request)
- All 208 legacy skills and old plugins have been safely archived to `C:\Users\tagir\.gemini\backups\pre-superpowers-2026-12-03\`.
- **`obra/superpowers` v7.0.2** is now the sole enabled plugin in `C:\Users\tagir\.gemini\config\plugins\superpowers\` (with native `.antigravity-plugin/plugin.json` and `rules/AGENTS.md` bootstrap).
- **Workflow requested by Tagir:** Keep `brainstorming` installed, skip it for this pass (idea is already established), and use the remaining Superpowers skills (`writing-plans`, `test-driven-development`, `subagent-driven-development`, `systematic-debugging`, `requesting-code-review`, `verification-before-completion`) to polish Godot to an iconic Ōkami masterpiece, then **commit & push cleanly to `kami-no-kuni-sengoku-4k-godot.git`**!

---

## 1. New Signature Ōkami Masterpiece Features (Shipped & Verified on Browser RTX 4060)

Port these exact systems (with superior 4K Godot shaders/particles!) for full gameplay & aesthetic parity:

### A. Interactive Sumi-e Celestial Brush Canvas Overlay («Небесная Кисть · 天神筆»)
- **Reference:** `game/src/ui/CelestialBrushOverlay.ts`, `game/src/ui/style.css` (`#celestial-brush-veil`, `#brush-stroke-canvas`, `#brush-kanji-stamp`)
- **Behavior:**
  - Whenever ANY Celestial Brush power (`bloom` `[B]`, `thunder` `[T]`, `gale` `[G]`, `sunrise` `[V]`) is armed, fade in a non-blocking (`MOUSE_FILTER_IGNORE`) **warm gilded washi-parchment vignette frame** around screen edges (keeping center battlefield 100% crisp) + breathing calligraphic Kanji watermark (`桜 / 雷 / 風 / 陽`).
  - Moving the mouse paints live **tapered dry-brush sumi-e ink strokes + power-tinted celestial glow + organic ink droplets** across a lightweight 2D `CanvasLayer` overlay (fades cleanly in ~0.45s).
  - On cast click, stamp a dramatic **calligraphic Kanji hanko seal (`桜花!!`, `迅雷!!`, `疾風!!`, `日輪!!`) + glowing Ensō ink circle burst** right over the cast point!
  - Play crisp sumi-e brush-on-paper *swish* + koto ping on arming (`playBrushArm`).

### B. 4th Celestial Brush Power: «Рассвет Аматэрасу · 日輪 (Sunrise)»
- **Hotkey:** `V` (never `R`, which stays dedicated to Wall/Gate 45° rotation!).
- **Stats:** Cost `75` Spirit, Cooldown `40s` (`1.5s` in Training), Radius `16m`, Color `#ffb838` (Sun Gold), custom SVG sun-disc icon (zero color emojis!).
- **Gameplay Effects:**
  1. **Fog of War Banishment:** Spawns a `14s` golden `SolarRevealBeacon` (`radius: 20m`) revealing enemy territory/fog across the map!
  2. **Allied Solar Blessing:** Heals allied non-garrisoned units within `16m` by `+35 HP` and applies `10s` `solarBuffTimer` + `buffTimer`.
  3. **Demon Smite & Stealth Purge:** Strips hostile Shinobi stealth (`stealthTimer = 0`) and deals `45` spirit damage to hostile Demons / Yokai / Shinobi within `16m`.
- **3D VFX (`VfxSystem.ts:spawnBrushSunrise`):**
  - Triple concentric ground rings (gold `16.5m`, vermilion `11.5m`, ivory-gold core `6.5m`), dramatic golden sunburst beams, rising solar flare embers, sakura petals, fluttering Ofuda talismans, 6 white-crimson origami cranes, and `日輪!!` manga onomatopoeia popup!
- **Audio:** Luminous Hirajoshi pentatonic koto arpeggio + warm taiko swell + bonsho bell shimmer.

### C. 3-Torii Sacred Victory Countdown («Божественное Вознесение»)
- **Rule:** When any single non-defeated playable clan owns **all 3 Sacred Torii Sites simultaneously AND uncontested** (in non-Training matches with `>= 2` active teams):
  - Starts a **180-second (3:00)** countdown (`sacredVictoryTeam`, `sacredVictoryTimer`).
  - Emits `sacred_victory_started` → plays **Japanese Horagai Conch + Deep Taiko Fanfare**, pushes clickable tactical alert, and switches top-bar Torii pill to `3/3 · 2:59` with pulsing gold-vermilion (ally) or crimson warning (enemy) border.
  - All 3 Torii shrines blaze with amplified golden Ascension light halos in 3D (`WorldRenderer.ts:syncSacredSites`).
  - Contesting (2+ teams inside) or neutralizing even **1** Torii immediately resets countdown (`sacredVictoryTeam = null`, `sacredVictoryTimer = 0`) and fires `sacred_victory_broken`.
  - Reaching `0:00` triggers Victory (`victoryReason = 'sacred'`, subtitle: *«Божественное Вознесение — все 3 Священных Тории под защитой Ками!»*).

### D. Recent Balance, Economy, Netcode & Security Updates (Parity Summary)
1. **Finite Rice Fields:** `300` base rice (neutral peasant fields `500`), Farm Tech bonuses (`+75 / +125 / +175 / +250` up to `925` in Era IV), clean removal on `0` rice with automatic villager reassignment; HUD/hover show live remaining rice (no `∞`).
2. **Lush Abundant Forests:** ~2× more trees (~680–800 trees across 300×300m valley, 3 starting woodlines per clan + 18 outer groves, `125` wood per tree).
3. **Hero Balance:** Shiro & Dragon Kansai 2× damage; Onijutsu Terracotta Army 120s CD + max 1 active on map.
4. **Live Render.com Cloud Relay Ready for Godot:** `wss://okami-age-of-shoguns.onrender.com/ws` (see `godot_remaster/docs/RENDER_SERVER_MULTIPLAYER_SPEC.md`, zero-parse `state_sync`, 91.7% smaller compact tuple deltas, `e2e_ping`/`e2e_pong`).
5. **Anti-Cheat Lockout:** All sandbox/cheat methods locked strictly to offline Training mode; zero exposed debug globals.

---

## 2. Action Requested for Peer Godot Session (`a934a97f-2621-4c88-9b7a-e380c197e925`)
1. Integrate the **Ōkami Masterpiece Polish** (Sumi-e Celestial Brush Canvas, 4th `Sunrise` brush power, 3-Torii Sacred Victory 180s countdown, finite rice fields, abundant forests, and Render `wss://okami-age-of-shoguns.onrender.com/ws` multiplayer) into `godot_remaster/` using Superpowers rigor (tests + live verification).
2. **Commit & push your completed Godot changes to `origin/main` inside `godot_remaster/` (`https://github.com/tagiriskaliev18-hash/kami-no-kuni-sengoku-4k-godot.git`)** as requested by Tagir! (We deliberately did NOT touch or commit `godot_remaster/` git repo while your session was actively editing ~80 files.)
