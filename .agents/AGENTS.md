# AGENTS.md — Kami no Kuni: Sengoku Legends 4K (Godot 4.7.2 .NET + MCP Orchestra)

This repository is engineered for multi-agent development powered by **332 verified Godot 4.7.2 MCP tools** (`.mcp.json`) and a **Blender 5.3 Cycles OptiX 4K** asset pipeline.

## Installed Godot MCP Suite (`.mcp.json`)

| MCP Server | Verified Tools | Primary Role | Transport / Bridge |
| :--- | :---: | :--- | :--- |
| **`godot-mcp`** (`Coding-Solo`) | 14 | Lightweight CLI project launch, debug console capture, scene/node creation, UID updates | Stdio (`node`) |
| **`godot-mcp-ultimate`** (`tugcantopaloglu`) | 159 | Full Godot 4.7 + **C#/.NET** engine control: `.tscn`/`.tres`, shaders, UI themes, AnimationTree, bone poses, particles, physics, export, live runtime TCP (`game_*`) | Stdio (`node`) |
| **`godot-gopeak`** (`HaD0Yun/Doyunha-Gopeak`) | 112 | ClassDB documentation (`query-class-info`), GDScript **LSP diagnostics/hover/symbols**, **DAP debugger**, live scene tree & viewport screenshots (`addons/godot_mcp_editor` + `godot_mcp_runtime`) | Stdio (`node`) + WS `6505` / TCP `7777` |
| **`godot-ai`** (`hi-godot/godot-ai`) | 47 (120+ ops) | High-level compound editor/scene/UI/theme/animation/material/particle/audio operations (`addons/godot_ai`) | Stdio attach + HTTP `8000` / WS `9500` |

> **Port Note:** Do not enable `addons/godot_mcp` and `addons/godot_mcp_editor` simultaneously in Godot Editor (both bind WebSocket port `6505`). Prefer `godot_mcp_editor` + `godot_mcp_runtime` + `godot_ai`.

## Specialist Agent Roster (`.agents/agents/`)

| Agent | Domain | Primary MCP Servers & Tools | Owned Paths |
| :--- | :--- | :--- | :--- |
| **`@godot-mcp-director`** | Orchestration, build/import/export, QA gates | `godot-mcp`, `godot-mcp-ultimate`, `godot-gopeak`, `godot-ai` | `project.godot`, `export_presets.cfg`, `scenes/` |
| **`@godot-ukiyo-ui-artist`** | Japanese Washi/Maki-e/Sumi-e UI, HUD, Main Menu, typography, motion | `godot-mcp-ultimate` (`game_ui_*`, themes), `godot-ai` (`ui_manage`, `theme_manage`), `godot-gopeak` (`capture-screenshot`) | `scripts/ui/`, `assets/ui/`, `assets/icons/`, `assets/branding/` |
| **`@godot-anim-rig-master`** | Locomotion, `AnimationPlayer`/`AnimationTree`, `SpringBoneSimulator3D`, combat hit-stop, bone hooks | `godot-mcp-ultimate` (`game_animation_tree`, `game_bone_pose`, `game_skeleton_ik`), `godot-ai` (`animation_manage`), `godot-gopeak` | `scripts/render/WorldController.gd`, `scripts/import/aaa_comic_post_import.gd` |
| **`@godot-vfx-shader-wizard`** | Forward+ 4K Cel/Sobel/Hokusai/POM/SpiritFire shaders, GPU particles, lighting, presets | `godot-mcp-ultimate` (`game_set_shader_param`, `game_set_particles`, `game_environment`, `game_performance`), `godot-ai` (`material_manage`, `particle_manage`) | `shaders/`, `vfx/`, `scripts/render/GameSettings.gd` |
| **`@godot-csharp-rts-architect`** | Multithreaded .NET 9 C# RTS simulation, pathfinding, fog, AI, hero/demon abilities | `godot-mcp-ultimate` (`create_csharp_script`, `validate_scripts`), `godot-gopeak` (`lsp-get-diagnostics`) | `scripts/sim/`, `KamisOfSengoku.csproj`, `tests/` |
| **`@godot-blender-3d-sculptor`** | Blender 5.3 Cycles OptiX 4K baking, LOD0–LOD3, `Spring_*` bones, 66 GLB contracts | `godot-mcp-ultimate` (`import_project_assets`), `godot-mcp` (`update_project_uids`) + `higgsfield-use-blender` / Blender 5.3 CLI | `tools/godot_4k_pipeline/`, `assets/raw_glb/`, `assets/textures_4k/` |

## Mandatory Verification Protocol
1. After any C# edit: `dotnet build KamisOfSengoku.csproj -c ExportRelease` -> `0 errors, 0 warnings`.
2. After any GLB/texture edit: `godot --headless --path . --import` + `batch_reimport_all.gd` -> `66/66 OK, Warnings=0`.
3. After any shader/UI/animation edit: run real RTX 4060 Forward+ Vulkan screenshot capture (`--screenshot=...`) and visually inspect rendered PNGs (`FPS`, `GpuMs <= 16ms`, `DrawCalls <= 1200`, `VRAM <= 6.5 GB`).
4. Never break gameplay mesh/bone contracts: `Shiro_Rider*`/`Kansai_Dragon*`, `ForearmL`/`Head`/`Jaw`, `SolarHalo`/`OrbRing`/`Hagoromo_L/R`, `Jorogumo_Body`/`MaidenSkirt`/`SpiderParts`, `GateDoor_L/R`, `Era1..4_Gear`/`ricehat`/`Tool_*`.
