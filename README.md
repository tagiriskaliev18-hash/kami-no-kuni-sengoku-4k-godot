# KAMI NO KUNI: SENGOKU LEGENDS — 4K AAA REMASTER (Godot 4.7+ .NET / Forward+)

Native 4K (3840×2160) stylized **Ukiyo-e / Sumi-e** Sengoku RTS remaster built on **Godot 4.7.2 .NET (C# + GDScript, Vulkan/D3D12 Forward+)** with a complete **Blender 5.3 + Cycles OptiX** 4K AAA asset pipeline.

> Visual direction: *Ōkami HD* × *Ghost of Tsushima* × *Hades II / Borderlands 4* × *Total War: Shogun 2*.

---

## Highlights

- **66 AAA Remastered 3D Models (`assets/raw_glb/` + `assets/scenes/*.tscn`)** with 4-tier LODs (`_LOD0`..`_LOD3`), `SpringBoneSimulator3D` secondary cloth/hair/whisker/banner physics, `AnimationTree`, `BoxOccluder3D`, and **350 baked 2K/4K PBR + ComicMask maps** (`Albedo + 0 A.D. Team Alpha`, `OpenGL +Y Normal`, `ORM`, `ComicMask`, `Emission`):
  - **3 Legendary Altar Heroes:** Shiro & Dragon Kansai (`95k tris`), Demon Onijutsu (`68k tris`), Dzumamoto (`62k tris`) — 12 active hero skills & full bone/mesh hooks.
  - **4 Demon Barracks Demons:** Akuryo (Shadow Fiend style), Suuiba, Jorogumo (maiden ↔ spider morph), Ondeko (5 floating *taiko* drums with 3D *mitsudomoe*).
  - **22 Japanese Buildings & Era Modules:** 3D *kawara* roof tiles, volumetric *ishigaki*, 23.5k-tri Komainu guardian pairs, articulated `GateDoor_L/R` castle gates.
  - **16 Clan Units:** 11 base units (including 14-mesh Villager with `Era1..4_Gear`, `ricehat`, `Tool_*` and dual-skin Cavalry) + **5 bespoke unique clan units** (`oda_tanegashima`, `takeda_akazonae`, `tokugawa_hatamoto`, `iga_jonin`, `uesugi_yamabushi`).
  - **21 Mythic Yokai, Fauna, Spherical-Normal Cloud Trees & Valley Props** + **20 seamless 4096×4096 POM Terrain maps**.
- **6 Custom Forward+ 4K Shaders (`shaders/`):** `okami_comic_master`, `sobel_ink_post`, `hero_hull_outline`, `hokusai_water_4k`, `terrain_4k_pom`, `sakura_petal`.
- **Multithreaded C# RTS Simulation (`scripts/sim/`):** Fixed 20 Hz simulation on a dedicated background worker (`0.15–0.77 ms/tick` at 458+ units), 5 playable Sengoku clans, 30 unit types, 18 buildings, 58 technologies, 4 eras, Celestial Brush powers, Kitsune vs Oni Karma alignment, Strategic AI, and Fog of War.
- **4K World, GPU VFX & Washi Scroll HUD:** SDFGI + Volumetric Fog + 180s Dawn/Day/Sunset/Night cycle, 40,000 chunked grass blades, 10,000 drifting sakura petals, pooled `GPUParticles3D` + 3D `Decal` VFX, 146 UI icons (`assets/icons/`), procedural Japanese audio, and 4 live graphics presets (`Low / Medium / High 4K FSR 2.2 / Ultra 4K Native + MSAA 4×`).

---

## Verified RTX 4060 Benchmarks (Vulkan 1.4 Forward+)

| Mode & Preset | FPS | GPU ms | C# Sim | Draw Calls | VRAM |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Skirmish — High (4K FSR 2.2 Ultra)** | **72 FPS** | **7.78 ms** | **0.17 ms** | **320** | **1.95 GB** |
| **StressTest400 — High (4 Clans, 458 Units, 110 Buildings, Night)** | **60 FPS** | **7.87–10.06 ms** | **0.68 ms** | **497–517** | **4.54 GB** |
| **StressTest400 — Ultra 4K (Native 1.0 + MSAA 4× + SDFGI + SSIL)** | **41 FPS** | **10.70–14.51 ms** | **0.71 ms** | **407** | **4.54 GB** |

---

## Quick Start (Build & Run from Source)

### Prerequisites
- **Godot 4.7.2+ .NET (Mono Edition)** + Windows Desktop Export Templates
- **.NET 9.0 SDK** (or .NET 8.0+)
- *(Optional, for asset regeneration)* **Blender 5.3** + Python 3.12 (`numpy`, `PIL`, `scipy`)

### 1. Import Assets & Build C# Simulation
```powershell
# Re-import all 66 GLBs and BPTC/BC7 2K/4K textures (generates .godot/ cache)
godot --headless --path . --import

# Build multithreaded C# RTS simulation
dotnet build KamisOfSengoku.csproj -c ExportRelease
```

### 2. Run in Godot or Export Standalone Windows `.exe`
```powershell
# Launch game directly
godot --path .

# Export standalone Windows x64 release executable
godot --headless --path . --export-release "Windows Desktop" "build/KamisOfSengoku_4K.exe"
```

---

## Repository Layout
- `project.godot`, `KamisOfSengoku.csproj`, `export_presets.cfg` — Godot 4.7 .NET Forward+ config
- `shaders/` — 6 custom 4K GLSL spatial shaders
- `scripts/sim/` — Multithreaded C# RTS simulation (`SimBridge`, `RtsSimulation`, `MapGenerator`, `NavGrid`, `FogOfWar`, `StrategicAi`)
- `scripts/import/` — Automated `EditorScenePostImport` (`aaa_comic_post_import.gd`), contract auditor, and BPTC/BC7 configurator
- `scripts/render/` & `scripts/ui/` — 4K World Renderer, RTS Camera/Input, Presets, Procedural Audio, Main Menu & Washi HUD
- `vfx/` — Pooled GPU particles, beams, lightning & 3D decals
- `assets/` — 66 AAA `.glb` models, 66 `.tscn` prefabs, 350 baked 2K/4K PBR/Comic textures, and 146 UI icons
- `tools/godot_4k_pipeline/` — Blender 5.3 Cycles OptiX 4K AAA remaster & verification scripts
- `docs/GODOT_4K_REMASTER_TZ.md` — Complete technical design specification
